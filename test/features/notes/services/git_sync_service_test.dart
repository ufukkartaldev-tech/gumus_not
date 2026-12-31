import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:connected_notebook/features/notes/services/git_sync_service.dart';

/// `.vault_key.json` wraps the Data Encryption Key with a password-derived KEK.
/// Committing it would hand an attacker the exact material needed for an
/// offline password guess, so the workspace repository must always ignore it.
void main() {
  late Directory repoDir;
  final service = GitSyncService();

  setUp(() async {
    repoDir = await Directory.systemTemp.createTemp('gumusnot_git_ignore');
  });

  tearDown(() async {
    if (repoDir.existsSync()) await repoDir.delete(recursive: true);
  });

  File ignoreFile() =>
      File(p.join(repoDir.path, GitSyncService.managedGitIgnoreFileName));

  group('GitSyncService managed .gitignore', () {
    test('creates a .gitignore that excludes the vault envelope and temp files',
        () async {
      final changed = await service.ensureIgnoreFile(repoDir.path);

      expect(changed, isTrue);
      expect(ignoreFile().existsSync(), isTrue);

      final content = await ignoreFile().readAsString();
      expect(content, startsWith('# Managed by GumusNot'));
      expect(content, contains('.vault_key.json'));
      expect(content, contains('*.tmp'));
    });

    test('preserves user rules and appends only the missing ones', () async {
      ignoreFile().writeAsStringSync('*.log\n.vault_key.json\n');

      final changed = await service.ensureIgnoreFile(repoDir.path);

      expect(changed, isTrue);
      final lines = (await ignoreFile().readAsString()).split('\n');
      expect(lines, contains('*.log'));
      expect(lines, contains('.vault_key.json'));
      expect(lines, contains('*.tmp'));
      // The existing rule must not be duplicated and no header is injected.
      expect(lines.where((line) => line == '.vault_key.json').length, 1);
      expect(lines.any((line) => line.startsWith('# Managed')), isFalse);
    });

    test('is idempotent once every managed rule is present', () async {
      await service.ensureIgnoreFile(repoDir.path);
      final firstPass = await ignoreFile().readAsString();

      final changedAgain = await service.ensureIgnoreFile(repoDir.path);

      expect(changedAgain, isFalse);
      expect(await ignoreFile().readAsString(), firstPass);
    });

    test('managed rules cover the wrapped vault key', () {
      expect(
        GitSyncService.managedGitIgnorePatterns,
        contains(GitSyncService.vaultKeyEnvelopeFileName),
      );
      expect(GitSyncService.vaultKeyEnvelopeFileName, '.vault_key.json');
    });
  });

  group('GitSyncService commit flow (requires git)', () {
    Future<bool> gitAvailable() async {
      try {
        final result = await Process.run('git', ['--version']);
        return result.exitCode == 0;
      } catch (_) {
        return false;
      }
    }

    test('commitChanges untracks an envelope that an earlier version committed',
        () async {
      if (!await gitAvailable()) return; // unit rules above still cover this.

      final repoDir = await Directory.systemTemp.createTemp('gn_git_flow');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      await Process.run('git', ['init'], workingDirectory: repoDir.path);
      File(p.join(repoDir.path, 'not.md'))
          .writeAsStringSync('---\ntitle: Not\n---\nIcerik');
      File(p.join(repoDir.path, '.vault_key.json'))
          .writeAsStringSync('{"ciphertext":"wrapped-dek"}');
      // Simulate the pre-fix repository: the envelope is already staged.
      await Process.run('git', ['add', '-A'], workingDirectory: repoDir.path);

      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      // The commit itself may fail without a configured identity; the index is
      // what this test asserts on.
      await service.commitChanges('protect vault envelope');

      final tracked = await Process.run(
        'git',
        ['ls-files'],
        workingDirectory: repoDir.path,
      );
      final trackedFiles = tracked.stdout.toString();

      expect(trackedFiles, isNot(contains('.vault_key.json')));
      expect(trackedFiles, contains('not.md'));
      expect(trackedFiles, contains('.gitignore'));
      expect(
        File(p.join(repoDir.path, '.vault_key.json')).existsSync(),
        isTrue,
        reason: 'the envelope must stay on disk, only the git index changes',
      );
    });

    test('sets local fallback git identity when global/local user config is unset',
        () async {
      if (!await gitAvailable()) return;

      final repoDir = await Directory.systemTemp.createTemp('gn_git_identity');
      final emptyConfig = File(p.join(repoDir.path, '.empty_gitconfig'))
        ..writeAsStringSync('');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      final env = <String, String>{
        'GIT_CONFIG_GLOBAL': emptyConfig.path,
        'GIT_CONFIG_NOSYSTEM': '1',
      };
      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
        processEnvironment: env,
      );

      await service.initRepo();
      File(p.join(repoDir.path, 'note.md'))
          .writeAsStringSync('---\ntitle: Identity\n---\nHello');

      final committed = await service.commitChanges('initial note');
      expect(committed, isTrue);
      expect(service.lastError, isNull);

      final nameRes = await Process.run(
        'git',
        ['config', '--local', '--get', 'user.name'],
        workingDirectory: repoDir.path,
        environment: env,
      );
      final emailRes = await Process.run(
        'git',
        ['config', '--local', '--get', 'user.email'],
        workingDirectory: repoDir.path,
        environment: env,
      );
      expect(nameRes.stdout.toString().trim(), GitSyncService.defaultGitUserName);
      expect(
        emailRes.stdout.toString().trim(),
        GitSyncService.defaultGitUserEmail,
      );
    });

    test('aborts automatic commit when repository has unresolved merge conflicts',
        () async {
      expect(GitSyncService.hasConflictStatus('UU note.md\n'), isTrue);
      expect(GitSyncService.hasConflictStatus('AA note.md\n'), isTrue);
      expect(GitSyncService.hasConflictStatus('DD note.md\n'), isTrue);
      expect(GitSyncService.hasConflictStatus('AU note.md\n'), isTrue);
      expect(GitSyncService.hasConflictStatus(' M note.md\n?? new.md\n'), isFalse);

      if (!await gitAvailable()) return;

      final repoDir = await Directory.systemTemp.createTemp('gn_git_conflict');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      await service.initRepo();

      final noteFile = File(p.join(repoDir.path, 'shared.md'));
      noteFile.writeAsStringSync('line 1\n');
      expect(await service.commitChanges('base'), isTrue);

      await Process.run(
        'git',
        ['checkout', '-b', 'side'],
        workingDirectory: repoDir.path,
      );
      noteFile.writeAsStringSync('side change\n');
      expect(await service.commitChanges('side edit'), isTrue);

      await Process.run(
        'git',
        ['checkout', 'main'],
        workingDirectory: repoDir.path,
      );
      noteFile.writeAsStringSync('main change\n');
      expect(await service.commitChanges('main edit'), isTrue);

      final mergeResult = await Process.run(
        'git',
        ['merge', 'side'],
        workingDirectory: repoDir.path,
      );
      expect(mergeResult.exitCode, isNot(0));

      final headBefore = (await Process.run(
        'git',
        ['rev-parse', 'HEAD'],
        workingDirectory: repoDir.path,
      ))
          .stdout
          .toString()
          .trim();

      final committed = await service.commitChanges('auto-save during conflict');
      expect(committed, isFalse);
      expect(service.hasUnresolvedConflicts, isTrue);
      expect(service.lastError, contains('conflict'));

      final headAfter = (await Process.run(
        'git',
        ['rev-parse', 'HEAD'],
        workingDirectory: repoDir.path,
      ))
          .stdout
          .toString()
          .trim();
      expect(headAfter, equals(headBefore));
    });

    test('handles missing and unreachable remotes gracefully without corrupting local state',
        () async {
      if (!await gitAvailable()) return;

      final repoDir = await Directory.systemTemp.createTemp('gn_git_remote');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      await service.initRepo();
      File(p.join(repoDir.path, 'local.md')).writeAsStringSync('offline note');
      expect(await service.commitChanges('local commit'), isTrue);

      expect(await service.hasConfiguredRemote(), isFalse);
      expect(await service.syncRemote(), isFalse);
      expect(service.lastError, isNull);

      await Process.run(
        'git',
        ['remote', 'add', 'origin', '/nonexistent/offline/remote.git'],
        workingDirectory: repoDir.path,
      );
      expect(await service.hasConfiguredRemote(), isTrue);
      expect(await service.syncRemote(), isFalse);
      expect(service.lastError, contains('git push failed'));
      expect(
        File(p.join(repoDir.path, 'local.md')).readAsStringSync(),
        'offline note',
      );
    });

    test('resolves pre-rename file paths in getNoteHistory and getNoteContentAtCommit',
        () async {
      if (!await gitAvailable()) return;

      final repoDir = await Directory.systemTemp.createTemp('gn_git_rename');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      await service.initRepo();

      const oldName = 'Eski Başlık.md';
      const newName = 'Yeni Başlık.md';
      const originalContent =
          '---\nid: 1\ntitle: Eski Başlık\n---\nİlk sürüm içeriği\n';
      const renamedContent =
          '---\nid: 1\ntitle: Yeni Başlık\n---\nİlk sürüm içeriği\n';

      File(p.join(repoDir.path, oldName)).writeAsStringSync(originalContent);
      expect(await service.commitChanges('create note'), isTrue);

      File(p.join(repoDir.path, oldName)).deleteSync();
      File(p.join(repoDir.path, newName)).writeAsStringSync(renamedContent);
      expect(await service.commitChanges('rename note'), isTrue);

      final history = await service.getNoteHistory(newName);
      expect(history.length, greaterThanOrEqualTo(2));
      expect(history.first.filePath, equals(newName));
      expect(history.last.filePath, equals(oldName));

      final restoredViaHistory = await service.getNoteContentAtCommit(
        newName,
        history.last.commitHash,
        filePathAtCommit: history.last.filePath,
      );
      expect(restoredViaHistory, equals(originalContent));

      // Verify a fresh service instance with an empty cache also resolves
      // the pre-rename path automatically.
      final freshService = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      final restoredCold = await freshService.getNoteContentAtCommit(
        newName,
        history.last.commitHash,
      );
      expect(restoredCold, equals(originalContent));
    });

    test('uses literal pathspecs so bracketed titles never match other notes',
        () async {
      if (!await gitAvailable()) return;

      final repoDir = await Directory.systemTemp.createTemp('gn_git_literal');
      addTearDown(() async {
        if (repoDir.existsSync()) await repoDir.delete(recursive: true);
      });

      final service = GitSyncService(
        repoPathResolver: () async => repoDir.path,
      );
      await service.initRepo();

      File(p.join(repoDir.path, 'Plan 1.md')).writeAsStringSync('Other note\n');
      expect(await service.commitChanges('add Plan 1'), isTrue);

      File(p.join(repoDir.path, 'Plan [1].md'))
          .writeAsStringSync('Bracketed note\n');
      expect(await service.commitChanges('add Plan [1]'), isTrue);

      final history = await service.getNoteHistory('Plan [1].md');
      expect(history, hasLength(1));
      expect(history.single.filePath, equals('Plan [1].md'));

      final content = await service.getNoteContentAtCommit(
        'Plan [1].md',
        history.single.commitHash,
        filePathAtCommit: history.single.filePath,
      );
      expect(content, equals('Bracketed note\n'));
    });
  });
}
