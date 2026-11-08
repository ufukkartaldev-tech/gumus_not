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
  });
}
