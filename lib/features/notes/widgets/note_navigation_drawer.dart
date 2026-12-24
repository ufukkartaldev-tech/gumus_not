import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:connected_notebook/features/graph/presentation/graph_view_screen.dart';
import 'package:connected_notebook/features/notes/models/note_model.dart';
import 'package:connected_notebook/features/notes/providers/note_provider.dart';
import 'package:connected_notebook/features/settings/presentation/settings_screen.dart';

class NoteNavigationDrawer extends StatelessWidget {
  final VoidCallback? onSelectAllNotes;
  final VoidCallback onSelectFavorites;
  final VoidCallback onOpenDailyNote;
  final VoidCallback onOpenRandomNote;
  final ValueChanged<String> onSelectFolder;
  final ValueChanged<String> onSelectTag;
  final VoidCallback? onCreateFolder;
  final ValueChanged<String>? onRenameFolder;
  final ValueChanged<String>? onDeleteFolder;

  const NoteNavigationDrawer({
    super.key,
    this.onSelectAllNotes,
    required this.onSelectFavorites,
    required this.onOpenDailyNote,
    required this.onOpenRandomNote,
    required this.onSelectFolder,
    required this.onSelectTag,
    this.onCreateFolder,
    this.onRenameFolder,
    this.onDeleteFolder,
  });

  int _countWords(List<Note> notes) {
    int count = 0;
    final wordRegex = RegExp(r'[\p{L}\p{N}_]+', unicode: true);
    for (final note in notes) {
      if (note.isEncrypted) continue;
      count += wordRegex.allMatches(note.content).length;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final noteProvider = Provider.of<NoteProvider>(context);
    final allNotes = noteProvider.notes;
    final trashedCount =
        allNotes.where((n) => n.tags.contains(NoteProvider.trashTag)).length;
    final nonTrashedNotes = allNotes
        .where((n) => !n.tags.contains(NoteProvider.trashTag))
        .toList();
    final activeNotes =
        nonTrashedNotes.where((n) => !n.tags.contains('arsiv')).toList();
    final archivedCount = nonTrashedNotes.length - activeNotes.length;
    final primary = theme.colorScheme.primary;

    return Drawer(
      backgroundColor: isDark ? const Color(0xFF161618) : const Color(0xFFF2F2F7),
      surfaceTintColor: Colors.transparent,
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            margin: EdgeInsets.zero,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(primary, const Color(0xFF1C1C1E), 0.15)!,
                  Color.lerp(primary, Colors.black, 0.42)!,
                ],
              ),
            ),
            accountName: const Text(
              'GümüşNot',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: Colors.white,
              ),
            ),
            accountEmail: Text(
              '${activeNotes.length} not • ${_countWords(activeNotes)} kelime',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.86),
                letterSpacing: -0.1,
              ),
            ),
            currentAccountPicture: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(
                CupertinoIcons.doc_text_fill,
                size: 32,
                color: primary,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              children: [
                _buildGroupedCard(
                  context,
                  children: [
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.tray_full_fill,
                      iconColor: primary,
                      title: 'Tüm Notlar',
                      count: activeNotes.length,
                      onTap: () {
                        Navigator.pop(context);
                        onSelectAllNotes?.call();
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.pin_fill,
                      iconColor: const Color(0xFFFF9F0A),
                      title: 'Sabitlenenler',
                      onTap: () {
                        Navigator.pop(context);
                        onSelectFavorites();
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.archivebox_fill,
                      iconColor: const Color(0xFF8E8E93),
                      title: 'Arşiv',
                      count: archivedCount > 0 ? archivedCount : null,
                      onTap: () {
                        Navigator.pop(context);
                        onSelectTag('arsiv');
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.trash_fill,
                      iconColor: const Color(0xFFFF3B30),
                      title: 'Çöp Kutusu',
                      count: trashedCount > 0 ? trashedCount : null,
                      onTap: () {
                        Navigator.pop(context);
                        onSelectTag(NoteProvider.trashTag);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildGroupedCard(
                  context,
                  children: [
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.calendar_today,
                      iconColor: const Color(0xFF34C759),
                      title: 'Bugünün Notu',
                      onTap: () {
                        Navigator.pop(context);
                        onOpenDailyNote();
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.shuffle,
                      iconColor: const Color(0xFFAF52DE),
                      title: 'Rastgele Not',
                      onTap: () {
                        Navigator.pop(context);
                        onOpenRandomNote();
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.calendar,
                      iconColor: const Color(0xFFFF3B30),
                      title: 'Takvim & Günlük',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context).pushNamed('/calendar');
                      },
                    ),
                    _buildDrawerTile(
                      context,
                      icon: CupertinoIcons.sparkles,
                      iconColor: const Color(0xFF5856D6),
                      title: 'Zihin Haritası',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const GraphViewScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildGroupedCard(
                  context,
                  children: [
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        leading: Icon(
                          CupertinoIcons.folder_fill,
                          color: primary,
                          size: 20,
                        ),
                        title: const Text(
                          'Klasörler',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        children: _buildFolderListForDrawer(
                          context,
                          noteProvider,
                        ),
                      ),
                    ),
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        leading: Icon(
                          CupertinoIcons.number,
                          color: primary,
                          size: 20,
                        ),
                        title: const Text(
                          'Etiketler',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        children: _buildTagListForDrawer(
                          context,
                          noteProvider,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(
            height: 0.5,
            thickness: 0.5,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.07),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
            child: _buildGroupedCard(
              context,
              children: [
                _buildDrawerTile(
                  context,
                  icon: CupertinoIcons.gear_solid,
                  iconColor: const Color(0xFF8E8E93),
                  title: 'Ayarlar',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedCard(
    BuildContext context, {
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) {
        items.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 50,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.06),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(13),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: items),
    );
  }

  Widget _buildDrawerTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    int? count,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -0.5),
      leading: Icon(icon, color: iconColor, size: 20),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
          color: theme.colorScheme.onSurface,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                count.toString(),
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 13,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          Icon(
            CupertinoIcons.chevron_forward,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  List<Widget> _buildTagListForDrawer(
    BuildContext context,
    NoteProvider noteProvider,
  ) {
    final tags = noteProvider.tagFrequency.keys
        .where((t) => t != 'arsiv' && t != NoteProvider.trashTag);

    if (tags.isEmpty) {
      return const [
        ListTile(
          dense: true,
          title: Text(
            'Henüz etiket yok',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ),
      ];
    }

    return tags
        .map(
          (tag) => ListTile(
            leading: const Icon(CupertinoIcons.number, size: 16),
            title: Text(tag, style: const TextStyle(fontSize: 13.5)),
            onTap: () {
              Navigator.pop(context);
              onSelectTag(tag);
            },
            contentPadding: const EdgeInsets.only(left: 28, right: 16),
            dense: true,
          ),
        )
        .toList();
  }

  List<Widget> _buildFolderListForDrawer(
    BuildContext context,
    NoteProvider noteProvider,
  ) {
    final folderList = noteProvider.folders;
    final activeNotes = noteProvider.notes
        .where(
          (n) =>
              !n.tags.contains('arsiv') &&
              !n.tags.contains(NoteProvider.trashTag),
        )
        .toList();

    final items = <Widget>[];
    if (folderList.isEmpty) {
      items.add(
        const ListTile(
          dense: true,
          title: Text(
            'Klasör bulunamadı',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          contentPadding: EdgeInsets.only(left: 28),
        ),
      );
    } else {
      items.addAll(
        folderList.map((folder) {
          final count =
              activeNotes.where((n) => n.folderName == folder).length;
          final canManage =
              folder != 'Genel' &&
              (onRenameFolder != null || onDeleteFolder != null);
          return ListTile(
            leading: const Icon(CupertinoIcons.folder, size: 17),
            title: Text(folder, style: const TextStyle(fontSize: 13.5)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  count.toString(),
                  style: TextStyle(
                    color: Theme.of(context).disabledColor,
                    fontSize: 12,
                  ),
                ),
                if (canManage)
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(CupertinoIcons.ellipsis, size: 16),
                    tooltip: 'Klasör Seçenekleri',
                    onSelected: (value) {
                      Navigator.pop(context);
                      if (value == 'rename') {
                        onRenameFolder?.call(folder);
                      } else if (value == 'delete') {
                        onDeleteFolder?.call(folder);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text('Yeniden Adlandır'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Klasörü Sil',
                          style: TextStyle(color: Color(0xFFFF3B30)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            onTap: () {
              Navigator.pop(context);
              onSelectFolder(folder);
            },
            contentPadding: const EdgeInsets.only(left: 28, right: 12),
            dense: true,
          );
        }),
      );
    }

    if (onCreateFolder != null) {
      items.add(
        ListTile(
          leading: Icon(
            CupertinoIcons.folder_badge_plus,
            size: 17,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            'Yeni Klasör',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
          ),
          onTap: () {
            Navigator.pop(context);
            onCreateFolder!();
          },
          contentPadding: const EdgeInsets.only(left: 28, right: 16),
          dense: true,
        ),
      );
    }

    return items;
  }
}
