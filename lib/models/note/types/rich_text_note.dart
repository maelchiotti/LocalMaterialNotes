part of '../note.dart';

/// Rich text note.
@JsonSerializable()
@Collection()
class RichTextNote extends Note {
  /// Empty content in fleather data representation.
  static const _emptyContent = '[{"insert":"\\n"}]';

  /// The content of the note, as rich text in the fleather representation.
  @JsonKey(defaultValue: _emptyContent)
  String content;

  /// A note with rich text content.
  RichTextNote({
    required super.archived,
    required super.deleted,
    required super.pinned,
    super.locked,
    required super.createdTime,
    required super.editedTime,
    super.archivedTime,
    super.deletedTime,
    required super.title,
    super.type = NoteType.richText,
    required this.content,
  });

  /// Rich text note with empty title and content.
  factory RichTextNote.empty() => RichTextNote(
    archived: false,
    deleted: false,
    pinned: false,
    createdTime: DateTime.now(),
    editedTime: DateTime.now(),
    title: '',
    content: _emptyContent,
  );

  /// Rich text note with the provided [content].
  factory RichTextNote.content(String content) => RichTextNote(
    archived: false,
    deleted: false,
    pinned: false,
    createdTime: DateTime.now(),
    editedTime: DateTime.now(),
    title: '',
    content: content,
  );

  /// Rich text note from [json] data.
  factory RichTextNote.fromJson(Map<String, dynamic> json) => _$RichTextNoteFromJson(json);

  /// Rich text note to JSON.
  @override
  Map<String, dynamic> toJson() => _$RichTextNoteToJson(this);

  /// Returns whether the [contentAsJson] is fleather data.
  static bool isFleatherData(dynamic contentAsJson) {
    try {
      final content = jsonDecode(contentAsJson);
      ParchmentDocument.fromJson(content);
    } catch (_) {
      return false;
    }

    return true;
  }

  /// Document containing the fleather content representation.
  ///
  /// If the [content] can't be decoded, returns a document with the raw [content] as plain text,
  /// so that it is still shown and never lost.
  @ignore
  ParchmentDocument get document {
    try {
      return ParchmentDocument.fromJson(jsonDecode(content) as List);
    } catch (exception, stackTrace) {
      // The exception itself is not logged, since it can contain a part of the content of the note
      logger.e(
        'Failed to decode the content of a rich text note (${exception.runtimeType}), showing it as plain text',
        null,
        stackTrace,
      );

      return ParchmentDocument.fromJson([
        {'insert': '$content\n'},
      ]);
    }
  }

  @ignore
  @override
  String get contentAsText => document.toPlainText();

  @ignore
  @override
  String get contentAsMarkdown => parchmentMarkdownCodec.encode(document);

  @ignore
  @override
  String get contentPreview {
    var content = '';

    for (final child in document.root.children) {
      final Iterable<Node> lines = child is BlockNode ? child.children : [child];

      for (final line in lines) {
        final operations = line.toDelta().toList();

        // The attributes of a line are carried by its line break, which is always its last operation
        final lineAttributes = operations.last.attributes ?? {};

        // Mark the checklist items, except the empty ones
        if (operations.length > 1 && lineAttributes['block'] == 'cl') {
          content += lineAttributes.containsKey('checked') ? '✅ ' : '⬜ ';
        }

        for (final operation in operations) {
          final data = operation.data;

          // Skip horizontal rules
          if (data is Map && data['_type'] == 'hr') {
            continue;
          }

          content += data.toString();
        }
      }
    }

    return content.trim();
  }

  @ignore
  @override
  bool get isContentEmpty => content == _emptyContent;
}
