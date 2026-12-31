import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/note_history.dart';

class GitSyncService {
  /// Ignore file the service keeps inside the notes workspace repository.
  static const String managedGitIgnoreFileName = '.gitignore';

  /// Password-protected vault envelope that wraps the Data Encryption Key.
  ///
  /// The envelope is exactly what an attacker needs for an offline password
  /// guess, so it must never enter git history.
  static const String vaultKeyEnvelopeFileName = '.vault_key.json';

  /// Rules the workspace repository must always ignore. `.vault_key.json`
  /// holds the wrapped DEK; `*.tmp` matches the atomic-write scratch files.
  static const List<String> managedGitIgnorePatterns = <String>[
    vaultKeyEnvelopeFileName,
    '*.tmp',
  ];

  static const String _managedIgnoreHeader =
      '# Managed by GumusNot: secrets and transient files stay out of git.\n';

  static const String defaultGitUserName = 'GumusNot';
  static const String defaultGitUserEmail = 'local@gumusnot.app';
  static const String _commitHeaderPrefix = 'COMMIT:';

  String? _repoPath;
  final Future<String> Function()? _repoPathResolver;
  final Duration commitDebounceDuration;
  final Map<String, String>? _processEnvironment;

  Timer? _debounceTimer;
  String? _pendingCommitMessage;
  bool _isRepoInitialized = false;
  bool _hasUnresolvedConflicts = false;
  String? _lastError;

  /// Maps current note fileName -> { commitHash: pathAtCommit } populated by
  /// `git log --follow --name-status`.
  final Map<String, Map<String, String>> _commitFilePaths =
      <String, Map<String, String>>{};

  /// Serializes all git subprocess invocations so rapid or concurrent note
  /// saves (`insertNotes`, fast auto-saves) never race on `.git/index.lock`.
  Future<void> _operationLock = Future<void>.value();

  GitSyncService({
    Future<String> Function()? repoPathResolver,
    this.commitDebounceDuration = const Duration(seconds: 4),
    Map<String, String>? processEnvironment,
  })  : _repoPathResolver = repoPathResolver,
        _processEnvironment = processEnvironment;

  bool get hasUnresolvedConflicts => _hasUnresolvedConflicts;
  String? get lastError => _lastError;

  Future<ProcessResult> _runGit(
    List<String> args,
    String workingDirectory, {
    bool logFailure = true,
    bool allowMalformedOutput = true,
  }) async {
    final stdoutCodec =
        allowMalformedOutput ? const Utf8Codec(allowMalformed: true) : utf8;
    final result = await Process.run(
      'git',
      args,
      workingDirectory: workingDirectory,
      environment: _processEnvironment,
      stdoutEncoding: stdoutCodec,
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    );
    if (result.exitCode != 0 && logFailure) {
      final stderrText = result.stderr.toString().trim();
      final detail = stderrText.isNotEmpty
          ? stderrText
          : result.stdout.toString().trim();
      debugPrint(
        'Git command failed (exit ${result.exitCode}): git ${args.join(' ')}'
        '${detail.isNotEmpty ? ' — $detail' : ''}',
      );
    }
    return result;
  }

  /// Returns `true` if `git status --porcelain` output contains any unmerged
  /// conflict entry (`UU`, `AA`, `DD`, `AU`, `UA`, `DU`, `UD`).
  @visibleForTesting
  static bool hasConflictStatus(String porcelainOutput) {
    if (porcelainOutput.trim().isEmpty) return false;
    for (final line in porcelainOutput.split('\n')) {
      if (line.length < 2) continue;
      final x = line[0];
      final y = line[1];
      if (x == 'U' ||
          y == 'U' ||
          (x == 'A' && y == 'A') ||
          (x == 'D' && y == 'D')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _ensureGitIdentity(String repoPath) async {
    final nameCheck = await _runGit(
      ['config', '--get', 'user.name'],
      repoPath,
      logFailure: false,
    );
    if (nameCheck.exitCode != 0 ||
        nameCheck.stdout.toString().trim().isEmpty) {
      await _runGit(
        ['config', '--local', 'user.name', defaultGitUserName],
        repoPath,
      );
    }

    final emailCheck = await _runGit(
      ['config', '--get', 'user.email'],
      repoPath,
      logFailure: false,
    );
    if (emailCheck.exitCode != 0 ||
        emailCheck.stdout.toString().trim().isEmpty) {
      await _runGit(
        ['config', '--local', 'user.email', defaultGitUserEmail],
        repoPath,
      );
    }
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    final previous = _operationLock;
    final nextLock = Completer<void>();
    _operationLock = nextLock.future;

    previous.whenComplete(() async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        nextLock.complete();
      }
    });

    return completer.future;
  }

  Future<String> getRepoPath() async {
    final resolver = _repoPathResolver;
    if (resolver != null) {
      final custom = await resolver();
      final dir = Directory(custom);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return custom;
    }

    if (_repoPath != null) return _repoPath!;
    final directory = await getApplicationDocumentsDirectory();
    final path = '${directory.path}/GumusNot/notes';
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _repoPath = path;
    return path;
  }

  Future<void> initRepo() async {
    return _synchronized(() async {
      final path = await getRepoPath();
      final gitDir = Directory('$path/.git');
      if (!await gitDir.exists()) {
        await _runGit(['init'], path);
        await _runGit(['branch', '-M', 'main'], path);
      }
      await _ensureGitIdentity(path);
      // Protect the vault envelope before anything is ever staged.
      await _protectVaultEnvelope(path);
      _isRepoInitialized = true;
    });
  }

  /// Writes the managed ignore rules into `<repoPath>/.gitignore`, preserving
  /// any rules the user already keeps there.
  ///
  /// Returns `true` when the file had to change, meaning at least one managed
  /// rule was missing. `.gitignore` alone never untracks an existing file, so
  /// [_protectVaultEnvelope] pairs this with a one-off index cleanup.
  @visibleForTesting
  Future<bool> ensureIgnoreFile(String repoPath) async {
    final ignoreFile = File(p.join(repoPath, managedGitIgnoreFileName));
    final existing =
        await ignoreFile.exists() ? await ignoreFile.readAsString() : '';
    final existingRules = existing
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toSet();

    final missing = managedGitIgnorePatterns
        .where((pattern) => !existingRules.contains(pattern))
        .toList();
    if (missing.isEmpty) return false;

    final buffer = StringBuffer(existing);
    if (existing.isNotEmpty && !existing.endsWith('\n')) buffer.write('\n');
    if (existing.trim().isEmpty) buffer.write(_managedIgnoreHeader);
    for (final pattern in missing) {
      buffer.writeln(pattern);
    }
    await ignoreFile.writeAsString(buffer.toString(), flush: true);
    return true;
  }

  /// Removes a previously tracked envelope from the index so the ignore rule
  /// takes effect in repositories created before it existed.
  ///
  /// This does not rewrite history: commits that already contain the envelope
  /// keep it, and purging those requires a deliberate manual rewrite.
  Future<void> _untrackVaultEnvelope(String repoPath) async {
    try {
      await _runGit(
        [
          'rm',
          '--cached',
          '-f',
          '--ignore-unmatch',
          '-q',
          '--',
          vaultKeyEnvelopeFileName,
        ],
        repoPath,
      );
    } catch (e) {
      debugPrint('Git untrack vault envelope error: $e');
    }
  }

  /// Repositories whose vault protection was already installed in this session.
  final Set<String> _vaultProtectionApplied = <String>{};

  /// Ensures [repoPath] never stages the vault envelope: installs the managed
  /// ignore rules and drops an envelope that was tracked before the rule
  /// existed. Runs at most once per repository per app session.
  Future<void> _protectVaultEnvelope(String repoPath) async {
    final key = p.normalize(repoPath).toLowerCase();
    if (_vaultProtectionApplied.contains(key)) return;

    await ensureIgnoreFile(repoPath);
    await _untrackVaultEnvelope(repoPath);
    _vaultProtectionApplied.add(key);
  }

  /// Queues a debounced asynchronous commit to avoid spawning OS processes
  /// on every rapid keystroke or 1.5s auto-save timer trigger.
  void queueCommit(String message) {
    _pendingCommitMessage = message;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(commitDebounceDuration, () async {
      await flushPendingCommits();
    });
  }

  /// Flushes any pending queued commit immediately.
  Future<bool> flushPendingCommits() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final message = _pendingCommitMessage;
    if (message == null) return false;
    _pendingCommitMessage = null;
    return await commitChanges(message);
  }

  Future<bool> commitChanges(String message) async {
    return _synchronized(() async {
      try {
        _lastError = null;
        final path = await getRepoPath();
        final gitDir = Directory('$path/.git');
        if (!_isRepoInitialized && !await gitDir.exists()) {
          final initResult = await _runGit(['init'], path);
          if (initResult.exitCode != 0) {
            _lastError =
                'git init failed (${initResult.exitCode}): ${initResult.stderr.toString().trim()}';
            return false;
          }
          await _runGit(['branch', '-M', 'main'], path);
          _isRepoInitialized = true;
        }

        // Check for unresolved merge/rebase conflicts BEFORE staging anything
        // so conflict markers are never committed automatically.
        final preStatus = await _runGit(['status', '--porcelain'], path);
        if (preStatus.exitCode != 0) {
          _lastError =
              'git status failed (${preStatus.exitCode}): ${preStatus.stderr.toString().trim()}';
          return false;
        }
        if (hasConflictStatus(preStatus.stdout.toString())) {
          _hasUnresolvedConflicts = true;
          _lastError =
              'Unresolved Git merge conflicts detected; automatic commit aborted.';
          debugPrint(_lastError);
          return false;
        }
        _hasUnresolvedConflicts = false;

        await _ensureGitIdentity(path);

        // Keep the vault envelope (and scratch files) out of the staging area,
        // and drop an envelope that an earlier version already tracked.
        await _protectVaultEnvelope(path);

        final addResult = await _runGit(['add', '-A'], path);
        if (addResult.exitCode != 0) {
          _lastError =
              'git add failed (${addResult.exitCode}): ${addResult.stderr.toString().trim()}';
          return false;
        }

        final statusResult = await _runGit(['status', '--porcelain'], path);
        if (statusResult.exitCode != 0) {
          _lastError =
              'git status failed (${statusResult.exitCode}): ${statusResult.stderr.toString().trim()}';
          return false;
        }
        if (statusResult.stdout.toString().trim().isEmpty) {
          return false; // Nothing to commit
        }

        final result = await _runGit(['commit', '-m', message], path);
        if (result.exitCode != 0) {
          final stderrText = result.stderr.toString().trim();
          final detail = stderrText.isNotEmpty
              ? stderrText
              : result.stdout.toString().trim();
          _lastError = 'git commit failed (${result.exitCode}): $detail';
          return false;
        }
        return true;
      } catch (e) {
        _lastError = 'Git commit error: $e';
        debugPrint(_lastError);
        return false;
      }
    });
  }

  /// Checks whether [remoteName] is configured on the workspace repository.
  Future<bool> hasConfiguredRemote({String remoteName = 'origin'}) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        final gitDir = Directory('$path/.git');
        if (!await gitDir.exists()) return false;
        final result = await _runGit(
          ['remote', 'get-url', remoteName],
          path,
          logFailure: false,
        );
        return result.exitCode == 0 &&
            result.stdout.toString().trim().isNotEmpty;
      } catch (e) {
        debugPrint('Git remote lookup error: $e');
        return false;
      }
    });
  }

  /// Pushes committed local changes to [remoteName] if one is configured.
  ///
  /// Missing remotes, offline/unreachable remotes, or unresolved conflicts are
  /// handled gracefully without mutating or corrupting local repository state.
  Future<bool> syncRemote({String remoteName = 'origin'}) async {
    return _synchronized(() async {
      try {
        _lastError = null;
        final path = await getRepoPath();
        final gitDir = Directory('$path/.git');
        if (!await gitDir.exists()) return false;

        final status = await _runGit(['status', '--porcelain'], path);
        if (status.exitCode != 0) {
          _lastError =
              'git status failed (${status.exitCode}): ${status.stderr.toString().trim()}';
          return false;
        }
        if (hasConflictStatus(status.stdout.toString())) {
          _hasUnresolvedConflicts = true;
          _lastError =
              'Unresolved Git merge conflicts detected; remote sync aborted.';
          debugPrint(_lastError);
          return false;
        }
        _hasUnresolvedConflicts = false;

        final remoteCheck = await _runGit(
          ['remote', 'get-url', remoteName],
          path,
          logFailure: false,
        );
        if (remoteCheck.exitCode != 0 ||
            remoteCheck.stdout.toString().trim().isEmpty) {
          return false;
        }

        final pushResult = await _runGit(['push', remoteName, 'HEAD'], path);
        if (pushResult.exitCode != 0) {
          _lastError =
              'git push failed (${pushResult.exitCode}): ${pushResult.stderr.toString().trim()}';
          return false;
        }
        return true;
      } catch (e) {
        _lastError = 'Git remote sync error: $e';
        debugPrint(_lastError);
        return false;
      }
    });
  }

  List<NoteHistory> _parseHistoryWithPaths(
    String rawOutput,
    String currentFileName,
  ) {
    final entries = <NoteHistory>[];
    final pathMap = <String, String>{};
    String? currentHeader;
    String? currentPath;

    void flushEntry() {
      if (currentHeader == null) return;
      final resolvedPath = currentPath ?? currentFileName;
      final history = NoteHistory.fromGitLog(
        currentHeader!,
        filePath: resolvedPath,
      );
      if (history.commitHash.isNotEmpty) {
        pathMap[history.commitHash] = resolvedPath;
      }
      entries.add(history);
      currentHeader = null;
      currentPath = null;
    }

    for (final rawLine in rawOutput.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      if (line.isEmpty) continue;
      if (line.startsWith(_commitHeaderPrefix)) {
        flushEntry();
        currentHeader = line.substring(_commitHeaderPrefix.length);
      } else if (currentHeader != null && currentPath == null) {
        final fields = line.split('\t');
        if (fields.length >= 3 &&
            (fields[0].startsWith('R') || fields[0].startsWith('C'))) {
          currentPath = fields[2];
        } else if (fields.length >= 2) {
          currentPath = fields[1];
        }
      }
    }
    flushEntry();

    if (pathMap.isNotEmpty) {
      _commitFilePaths[currentFileName] = pathMap;
    }
    return entries;
  }

  Future<List<NoteHistory>> _loadHistoryUnlocked(
    String path,
    String fileName,
  ) async {
    // Use --literal-pathspecs + --follow --name-status with quotepath disabled
    // so bracketed titles (e.g. `Plan [1].md`) never glob-match other notes and
    // renamed notes (including non-ASCII/Turkish filenames) retain exact paths.
    final result = await _runGit(
      [
        '--literal-pathspecs',
        '-c',
        'core.quotepath=false',
        'log',
        '--follow',
        '--name-status',
        '--pretty=format:$_commitHeaderPrefix%H|%an|%cI|%s',
        '--',
        fileName,
      ],
      path,
    );

    if (result.exitCode == 0) {
      final output = result.stdout.toString().trim();
      if (output.isEmpty) return [];
      return _parseHistoryWithPaths(output, fileName);
    }
    return [];
  }

  Future<String> _resolveFilePathAtCommit(
    String path,
    String fileName,
    String commitHash,
    String? explicitFilePath,
  ) async {
    if (explicitFilePath != null && explicitFilePath.isNotEmpty) {
      return explicitFilePath;
    }
    final cached = _commitFilePaths[fileName]?[commitHash];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    await _loadHistoryUnlocked(path, fileName);
    return _commitFilePaths[fileName]?[commitHash] ?? fileName;
  }

  Future<List<NoteHistory>> getNoteHistory(String fileName) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        return await _loadHistoryUnlocked(path, fileName);
      } catch (e) {
        debugPrint('Git log error: $e');
      }
      return [];
    });
  }

  Future<NoteDiff?> getNoteDiff(
    String fileName,
    String commitHash, {
    String? filePathAtCommit,
  }) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        final resolvedPath = await _resolveFilePathAtCommit(
          path,
          fileName,
          commitHash,
          filePathAtCommit,
        );
        final result = await _runGit(
          ['--literal-pathspecs', 'show', commitHash, '--', resolvedPath],
          path,
        );

        if (result.exitCode == 0) {
          return NoteDiff(
            commitHash: commitHash,
            diffContent: result.stdout.toString(),
          );
        }
      } catch (e) {
        debugPrint('Git diff error: $e');
      }
      return null;
    });
  }

  Future<String?> getNoteContentAtCommit(
    String fileName,
    String commitHash, {
    String? filePathAtCommit,
  }) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        final resolvedPath = await _resolveFilePathAtCommit(
          path,
          fileName,
          commitHash,
          filePathAtCommit,
        );
        final result = await _runGit(
          ['show', '$commitHash:$resolvedPath'],
          path,
          allowMalformedOutput: false,
        );
        if (result.exitCode == 0) {
          return result.stdout.toString();
        }
      } catch (e) {
        debugPrint('Git show file at commit error: $e');
      }
      return null;
    });
  }

  void dispose() {
    _debounceTimer?.cancel();
  }
}
