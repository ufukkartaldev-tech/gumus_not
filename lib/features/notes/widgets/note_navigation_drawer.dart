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
    // Unicode-aware word matcher so Turkish letters (ç, ğ, ı, İ, ö, ş, ü) do
    // not split single words into multiple tokens.
    final wordRegex = RegExp(r'[\p{L}\p{N}_]+', unicode: true);
    for (final note in notes) {
      if (note.isEncrypted) continue;
      count += wordRegex.allMatches(note.content).length;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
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
    final primary = Theme.of(context).primaryColor;

    return Drawer(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            // A theme-derived gradient replaces the header background image:
            // `assets/header_bg.png` was never shipped nor declared in
            // `pubspec.yaml`, so the old AssetImage silently failed to load and
            // left a broken header (the onError callback swallowed the failure).
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primary,
                  Color.lerp(primary, Colors.black, 0.35)!,
                ],
              ),
            ),
            accountName: const Text(
              'GümüşNot',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            accountEmail: Text(
              '${activeNotes.length} not • ${_countWords(activeNotes)} kelime',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.9)),
            ),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Text(
                'GN',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).primaryColor,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: const Text('Tüm Notlar'),
                  trailing: Text(
                    activeNotes.length.toString(),
                    style: TextStyle(
                      color: Theme.of(context).disabledColor,
                      fontSize: 12,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    onSelectAllNotes?.call();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.push_pin_outlined, color: Colors.amber),
                  title: const Text('Sabitlenenler'),
                  onTap: () {
                    Navigator.pop(context);
                    onSelectFavorites();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.archive_outlined, color: Colors.blueGrey),
                  title: const Text('Arşiv'),
                  trailing: archivedCount > 0
                      ? Text(
                          archivedCount.toString(),
                          style: TextStyle(
                            color: Theme.of(context).disabledColor,
                            fontSize: 12,
                          ),
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    onSelectTag('arsiv');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  title: const Text('Çöp Kutusu'),
                  trailing: trashedCount > 0
                      ? Text(
                          trashedCount.toString(),
                          style: TextStyle(
                            color: Theme.of(context).disabledColor,
                            fontSize: 12,
                          ),
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    onSelectTag(NoteProvider.trashTag);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.today),
                  title: const Text('Bugünün Notu'),
                  onTap: () {
                    Navigator.pop(context);
                    onOpenDailyNote();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.shuffle),
                  title: const Text('Rastgele Not'),
                  onTap: () {
                    Navigator.pop(context);
                    onOpenRandomNote();
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.calendar_month_outlined,
                    color: Colors.orangeAccent,
                  ),
                  title: const Text('Takvim & Günlük'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.of(context).pushNamed('/calendar');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.hub, color: Colors.indigoAccent),
                  title: const Text('Zihin Haritası'),
                  subtitle: const Text('İlişkisel Görünüm'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const GraphViewScreen()),
                    );
                  },
                ),
                const Divider(),
                ExpansionTile(
                  leading: const Icon(Icons.folder_open),
                  title: const Text('Klasörler'),
                  children: _buildFolderListForDrawer(context, noteProvider),
                ),
                ExpansionTile(
                  leading: const Icon(Icons.label_outline),
                  title: const Text('Etiketler'),
                  children: _buildTagListForDrawer(context, noteProvider),
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Ayarlar'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  List<Widget> _buildTagListForDrawer(
    BuildContext context,
    NoteProvider noteProvider,
  ) {
    final tags = noteProvider.tagFrequency.keys
        .where((t) => t != 'arsiv' && t != NoteProvider.trashTag);

    if (tags.isEmpty) {
      return [
        const ListTile(
          title: Text('Henüz etiket yok', style: TextStyle(color: Colors.grey)),
        ),
      ];
    }

    return tags
        .map(
          (tag) => ListTile(
            leading: const Icon(Icons.label, size: 18),
            title: Text(tag),
            onTap: () {
              Navigator.pop(context);
              onSelectTag(tag);
            },
            contentPadding: const EdgeInsets.only(left: 32, right: 16),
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
          title: Text('Klasör bulunamadı', style: TextStyle(color: Colors.grey)),
          contentPadding: EdgeInsets.only(left: 32),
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
            leading: const Icon(Icons.folder_outlined, size: 18),
            title: Text(folder),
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
                    icon: const Icon(Icons.more_vert, size: 18),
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
                          style: TextStyle(color: Colors.red),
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
            contentPadding: const EdgeInsets.only(left: 32, right: 12),
            dense: true,
          );
        }),
      );
    }

    if (onCreateFolder != null) {
      items.add(
        ListTile(
          leading: Icon(
            Icons.create_new_folder_outlined,
            size: 18,
            color: Theme.of(context).primaryColor,
          ),
          title: Text(
            'Yeni Klasör',
            style: TextStyle(
              color: Theme.of(context).primaryColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          onTap: () {
            Navigator.pop(context);
            onCreateFolder!();
          },
          contentPadding: const EdgeInsets.only(left: 32, right: 16),
          dense: true,
        ),
      );
    }

    return items;
  }
}
