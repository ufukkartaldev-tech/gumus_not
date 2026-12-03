import 'dart:async';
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

  String? _repoPath;
  final Future<String> Function()? _repoPathResolver;
  final Duration commitDebounceDuration;

  Timer? _debounceTimer;
  String? _pendingCommitMessage;
  bool _isRepoInitialized = false;

  /// Serializes all git subprocess invocations so rapid or concurrent note
  /// saves (`insertNotes`, fast auto-saves) never race on `.git/index.lock`.
  Future<void> _operationLock = Future<void>.value();

  GitSyncService({
    Future<String> Function()? repoPathResolver,
    this.commitDebounceDuration = const Duration(seconds: 4),
  }) : _repoPathResolver = repoPathResolver;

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
        await Process.run('git', ['init'], workingDirectory: path);
        await Process.run('git', ['branch', '-M', 'main'], workingDirectory: path);
      }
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
      await Process.run(
        'git',
        [
          'rm',
          '--cached',
          '-f',
          '--ignore-unmatch',
          '-q',
          '--',
          vaultKeyEnvelopeFileName,
        ],
        workingDirectory: repoPath,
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
        final path = await getRepoPath();
        final gitDir = Directory('$path/.git');
        if (!_isRepoInitialized && !await gitDir.exists()) {
          await Process.run('git', ['init'], workingDirectory: path);
          await Process.run('git', ['branch', '-M', 'main'], workingDirectory: path);
          _isRepoInitialized = true;
        }

        // Keep the vault envelope (and scratch files) out of the staging area,
        // and drop an envelope that an earlier version already tracked.
        await _protectVaultEnvelope(path);

        await Process.run('git', ['add', '-A'], workingDirectory: path);

        final statusResult = await Process.run(
          'git',
          ['status', '--porcelain'],
          workingDirectory: path,
        );
        if (statusResult.stdout.toString().trim().isEmpty) {
          return false; // Nothing to commit
        }

        final result = await Process.run(
          'git',
          ['commit', '-m', message],
          workingDirectory: path,
        );
        return result.exitCode == 0;
      } catch (e) {
        debugPrint('Git commit error: $e');
        return false;
      }
    });
  }

  Future<List<NoteHistory>> getNoteHistory(String fileName) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        // Use --follow so history is preserved across note title (file) renames
        final result = await Process.run(
          'git',
          ['log', '--follow', '--pretty=format:%H|%an|%cI|%s', '--', fileName],
          workingDirectory: path,
        );

        if (result.exitCode == 0) {
          final output = result.stdout.toString().trim();
          if (output.isEmpty) return [];

          return output
              .split('\n')
              .map((line) => NoteHistory.fromGitLog(line))
              .toList();
        }
      } catch (e) {
        debugPrint('Git log error: $e');
      }
      return [];
    });
  }

  Future<NoteDiff?> getNoteDiff(String fileName, String commitHash) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        final result = await Process.run(
          'git',
          ['show', commitHash, '--', fileName],
          workingDirectory: path,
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
    String commitHash,
  ) async {
    return _synchronized(() async {
      try {
        final path = await getRepoPath();
        final result = await Process.run(
          'git',
          ['show', '$commitHash:$fileName'],
          workingDirectory: path,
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
