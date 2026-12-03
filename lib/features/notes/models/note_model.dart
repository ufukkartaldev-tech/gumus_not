import 'package:connected_notebook/core/utils/markdown_cleaner.dart';

class Template {
  final int? id;
  final String name;
  final String content;
  final String category;
  final String description;
  final String? icon;
  final int createdAt;

  Template({
    this.id,
    required this.name,
    required this.content,
    required this.category,
    this.description = '',
    this.icon,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'content': content,
      'category': category,
      'description': description,
      'icon': icon,
      'created_at': createdAt,
    };
  }

  factory Template.fromMap(Map<String, dynamic> map) {
    return Template(
      id: map['id'],
      name: map['name'] ?? '',
      content: map['content'] ?? '',
      category: map['category'] ?? '',
      description: map['description'] ?? '',
      icon: map['icon'],
      createdAt: map['created_at'] ?? 0,
    );
  }

  Template copyWith({
    int? id,
    String? name,
    String? content,
    String? category,
    String? description,
    String? icon,
    int? createdAt,
  }) {
    return Template(
      id: id ?? this.id,
      name: name ?? this.name,
      content: content ?? this.content,
      category: category ?? this.category,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() {
    return 'Template(id: $id, name: $name, category: $category)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Template && other.id == id!;
  }

  @override
  int get hashCode => id!.hashCode;
}

class Note {
  final int? id;
  String title;
  String content;
  int createdAt;
  int updatedAt;
  bool isEncrypted;
  List<String> tags;
  int? color; // New field for storing color value (0xFF... int)
  String folderName; // Folder/category name for organization
  String? emojiIcon; // New field for Notion-like icon

  // Memoized result of [inlineTags], valid while [content] is unchanged.
  String? _inlineTagsSource;
  List<String> _inlineTagsCache = const [];

  Note({
    this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.isEncrypted = false,
    this.tags = const [],
    this.color,
    this.folderName = 'Genel', // Default folder
    this.emojiIcon,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_encrypted': isEncrypted ? 1 : 0,
      'tags': tags.join(','),
      'color': color,
      'folder_name': folderName,
      'emoji_icon': emojiIcon,
    };
  }

  factory Note.fromMap(Map<String, dynamic> map) {
    return Note(
      id: map['id'],
      title: map['title'] ?? '',
      content: map['content'] ?? '',
      createdAt: map['created_at'] ?? 0,
      updatedAt: map['updated_at'] ?? 0,
      isEncrypted: (map['is_encrypted'] ?? 0) == 1,
      tags: (map['tags'] as String? ?? '').split(',').where((tag) => tag.isNotEmpty).toList(),
      color: map['color'],
      folderName: map['folder_name'] ?? 'Genel',
      emojiIcon: map['emoji_icon'],
    );
  }

  Note copyWith({
    int? id,
    String? title,
    String? content,
    int? createdAt,
    int? updatedAt,
    bool? isEncrypted,
    List<String>? tags,
    int? color,
    String? folderName,
    String? emojiIcon,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      tags: tags ?? this.tags,
      color: color ?? this.color,
      folderName: folderName ?? this.folderName,
      emojiIcon: emojiIcon ?? this.emojiIcon,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'isEncrypted': isEncrypted,
      'tags': tags,
      'color': color,
      'folderName': folderName,
    };
  }

  factory Note.fromJson(Map<String, dynamic> json) {
    return Note(
      id: json['id'],
      title: json['title'] ?? '',
      content: json['content'] ?? '',
      createdAt: json['createdAt'] ?? 0,
      updatedAt: json['updatedAt'] ?? 0,
      isEncrypted: json['isEncrypted'] ?? false,
      tags: List<String>.from(json['tags'] ?? []),
      color: json['color'],
      folderName: json['folderName'] ?? 'Genel',
    );
  }

  List<String> extractLinks() {
    final RegExp linkRegex = RegExp(r'\[\[([^\[\]]+)\]\]');
    final matches = linkRegex.allMatches(content);
    final results = <String>[];
    for (final match in matches) {
      final raw = match.group(1);
      if (raw == null || raw.isEmpty) continue;
      final pipeIndex = raw.indexOf('|');
      final target = (pipeIndex == -1 ? raw : raw.substring(0, pipeIndex)).trim();
      if (target.isNotEmpty) {
        results.add(target);
      }
    }
    return results;
  }

  /// `#hashtag` tags written inside the note body (lower-cased, code blocks
  /// ignored). Encrypted notes expose none, because their body is ciphertext
  /// or must stay private while locked.
  ///
  /// These are derived on read and never persisted to the frontmatter, so
  /// removing a hashtag from the body also removes the tag.
  List<String> get inlineTags {
    if (isEncrypted) return const [];
    if (!identical(_inlineTagsSource, content)) {
      _inlineTagsCache =
          List.unmodifiable(MarkdownCleaner.extractHashtags(content));
      _inlineTagsSource = content;
    }
    return _inlineTagsCache;
  }

  /// Frontmatter [tags] merged with [inlineTags]. Duplicates are removed
  /// case-insensitively; the frontmatter spelling wins and comes first.
  ///
  /// Use this for reading (filtering, counting, searching, display). Write
  /// paths must keep editing [tags] so derived tags never leak into storage.
  List<String> get allTags {
    final inline = inlineTags;
    if (inline.isEmpty) return tags;

    final seen = <String>{};
    final merged = <String>[];
    for (final tag in [...tags, ...inline]) {
      final clean = tag.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        merged.add(clean);
      }
    }
    return merged;
  }

  String get excerpt {
    if (isEncrypted) return '🔒 Şifreli not';
    final cleanContent = MarkdownCleaner.clean(content);
    if (cleanContent.length <= 100) {
      return cleanContent;
    }
    final candidate = cleanContent.substring(0, 97);
    final lastSpace = candidate.lastIndexOf(' ');
    if (lastSpace > 50) {
      return '${candidate.substring(0, lastSpace)}...';
    }
    return '$candidate...';
  }

  int get wordCount {
    if (content.trim().isEmpty) return 0;
    return content.trim().split(RegExp(r'\s+')).length;
  }

  int get readingTime {
    final words = wordCount;
    if (words == 0) return 0;
    // Average reading speed is 200-250 words per minute
    return (words / 200).ceil();
  }

  @override
  String toString() {
    return 'Note(id: $id, title: $title, createdAt: $DateTime.fromMillisecondsSinceEpoch(createdAt))';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Note && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class Backlink {
  final int? id;
  final int sourceNoteId;
  final int targetNoteId;
  final String linkText;
  final int createdAt;

  Backlink({
    this.id,
    required this.sourceNoteId,
    required this.targetNoteId,
    required this.linkText,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'source_note_id': sourceNoteId,
      'target_note_id': targetNoteId,
      'link_text': linkText,
      'created_at': createdAt,
    };
  }

  factory Backlink.fromMap(Map<String, dynamic> map) {
    return Backlink(
      id: map['id'],
      sourceNoteId: map['source_note_id'],
      targetNoteId: map['target_note_id'],
      linkText: map['link_text'] ?? '',
      createdAt: map['created_at'] ?? 0,
    );
  }

  @override
  String toString() {
    return 'Backlink(id: $id, sourceNoteId: $sourceNoteId, targetNoteId: $targetNoteId, linkText: $linkText)';
  }
}
