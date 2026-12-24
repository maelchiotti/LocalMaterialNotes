import 'dart:convert';
import 'dart:isolate';

import 'package:collection/collection.dart';
import 'package:isar_community/isar.dart';

import '../../common/preferences/enums/sort_method.dart';
import '../../models/label/label.dart';
import '../../models/note/note.dart';
import '../../models/note/types/note_type.dart';
import '../database_service.dart';

/// A note found by a search, identified by its [type] (its collection) and its [isarId].
typedef SearchResult = ({NoteType type, int isarId});

/// The parameters of a search, sent to the isolate that performs it.
///
/// They include the preferences that the search needs, because they can't be read in the isolate.
typedef SearchParameters = ({
  String databaseName,
  String databaseDirectory,
  List<String> words,
  bool archived,
  bool deleted,
  String? label,
  bool lockNote,
  bool lockLabel,
  SortMethod sortMethod,
  bool sortAscending,
  int contentLimit,
});

/// The notes found by a search: all the ones whose title matches every word, then at most a limit of the ones whose
/// content does.
typedef SearchResults = ({List<SearchResult> titleMatches, List<SearchResult> contentMatches});

/// The searches in one collection of notes, that return the IDs of the notes found.
typedef _CollectionSearch = ({
  NoteType type,
  IsarCollection<Note> collection,
  Future<List<int>> Function() searchTitles,
  Future<List<int>> Function() searchContents,
});

/// The number of notes read at once when searching the contents.
const _batchSize = 50;

/// Searches the notes matching the [parameters] in a new isolate, so that the search doesn't freeze the interface.
///
/// Top-level function, so that the closure sent to the isolate only captures the [parameters].
Future<SearchResults> searchNotesInIsolate(SearchParameters parameters) {
  return Isolate.run(() => _searchNotes(parameters));
}

/// Searches the notes matching the [parameters], with an instance of the database opened for this isolate.
///
/// A note matches when each word starts a word of its title, or is contained in its content. The content of the notes
/// that require an authentication is never searched, so that the results never reveal what they contain.
///
/// Only returns the identifiers of the notes, so that the notes are loaded by the main isolate.
Future<SearchResults> _searchNotes(SearchParameters parameters) async {
  final database = await Isar.open(
    DatabaseService.schemas,
    name: parameters.databaseName,
    directory: parameters.databaseDirectory,
    inspector: false,
  );

  try {
    final searches = _collectionSearches(database, parameters);

    final titleMatches = <SearchResult>{};
    for (final search in searches) {
      final ids = await search.searchTitles();
      titleMatches.addAll(ids.map((id) => (type: search.type, isarId: id)));
    }

    // The first content matches in the order of the notes list. The notes are read by batches and only the first ones
    // are kept, so that a search that matches everything doesn't hold every note in memory
    var contentMatches = <Note>[];
    if (parameters.contentLimit > 0) {
      for (final search in searches) {
        final ids = await search.searchContents();
        final candidates = ids.where((id) => !titleMatches.contains((type: search.type, isarId: id)));

        for (final batch in candidates.slices(_batchSize)) {
          final notes = (await search.collection.getAll(batch)).nonNulls;

          contentMatches = [...contentMatches, ...notes.where((note) => _contentMatches(note, parameters))]
              .sorted(
                (a, b) => a.compareWith(b, sortMethod: parameters.sortMethod, sortAscending: parameters.sortAscending),
              )
              .take(parameters.contentLimit)
              .toList();
        }
      }
    }

    return (
      titleMatches: titleMatches.toList(),
      contentMatches: contentMatches.map((note) => (type: note.type, isarId: note.isarId)).toList(),
    );
  } finally {
    await database.close();
  }
}

/// Returns the searches of the [parameters] in each collection of notes of the [database].
List<_CollectionSearch> _collectionSearches(Isar database, SearchParameters parameters) {
  final words = parameters.words;
  final archived = parameters.archived;
  final deleted = parameters.deleted;
  final label = parameters.label;

  final plainTextNotes = database.plainTextNotes
      .filter()
      .archivedEqualTo(archived)
      .deletedEqualTo(deleted)
      .optional(label != null, (q) => q.labels((q2) => q2.nameEqualTo(label!)));
  final markdownNotes = database.markdownNotes
      .filter()
      .archivedEqualTo(archived)
      .deletedEqualTo(deleted)
      .optional(label != null, (q) => q.labels((q2) => q2.nameEqualTo(label!)));
  final richTextNotes = database.richTextNotes
      .filter()
      .archivedEqualTo(archived)
      .deletedEqualTo(deleted)
      .optional(label != null, (q) => q.labels((q2) => q2.nameEqualTo(label!)));
  final checklistNotes = database.checklistNotes
      .filter()
      .archivedEqualTo(archived)
      .deletedEqualTo(deleted)
      .optional(label != null, (q) => q.labels((q2) => q2.nameEqualTo(label!)));

  return [
    (
      type: NoteType.plainText,
      collection: database.plainTextNotes,
      searchTitles: () => plainTextNotes
          .allOf<String, PlainTextNote>(words, (q, word) => q.titleIndexedElementStartsWith(word))
          .isarIdProperty()
          .findAll(),
      searchContents: () => plainTextNotes
          .allOf<String, PlainTextNote>(
            words,
            (q, word) => q.group(
              (q2) => q2.titleIndexedElementStartsWith(word).or().contentContains(word, caseSensitive: false),
            ),
          )
          .isarIdProperty()
          .findAll(),
    ),
    (
      type: NoteType.markdown,
      collection: database.markdownNotes,
      searchTitles: () => markdownNotes
          .allOf<String, MarkdownNote>(words, (q, word) => q.titleIndexedElementStartsWith(word))
          .isarIdProperty()
          .findAll(),
      searchContents: () => markdownNotes
          .allOf<String, MarkdownNote>(
            words,
            (q, word) => q.group(
              (q2) => q2.titleIndexedElementStartsWith(word).or().contentContains(word, caseSensitive: false),
            ),
          )
          .isarIdProperty()
          .findAll(),
    ),
    (
      type: NoteType.richText,
      collection: database.richTextNotes,
      searchTitles: () => richTextNotes
          .allOf<String, RichTextNote>(words, (q, word) => q.titleIndexedElementStartsWith(word))
          .isarIdProperty()
          .findAll(),
      // All the notes, checked in Dart: their content is JSON, in which a word partly formatted is split
      searchContents: () => richTextNotes.isarIdProperty().findAll(),
    ),
    (
      type: NoteType.checklist,
      collection: database.checklistNotes,
      searchTitles: () => checklistNotes
          .allOf<String, ChecklistNote>(words, (q, word) => q.titleIndexedElementStartsWith(word))
          .isarIdProperty()
          .findAll(),
      searchContents: () => checklistNotes
          .allOf<String, ChecklistNote>(
            words,
            (q, word) => q.group(
              (q2) => q2.titleIndexedElementStartsWith(word).or().textsElementContains(word, caseSensitive: false),
            ),
          )
          .isarIdProperty()
          .findAll(),
    ),
  ];
}

/// Returns whether the [note], returned by the search in the contents of its collection, really matches.
///
/// The content of a note that requires an authentication is never searched.
bool _contentMatches(Note note, SearchParameters parameters) {
  final requiresAuthentication = (parameters.lockNote && note.locked) || (parameters.lockLabel && note.hasLockedLabel);
  if (requiresAuthentication) {
    return false;
  }

  // The content of the other types is already checked by the query
  if (note is! RichTextNote) {
    return true;
  }

  final titleWords = note.titleIndexed;
  final content = _richTextContent(note).toLowerCase();

  return parameters.words.every(
    (word) => content.contains(word) || titleWords.any((titleWord) => titleWord.startsWith(word)),
  );
}

/// Returns the text of the rich text [note], or its raw content if it can't be decoded.
///
/// Only joins the texts of the operations: every rich text note is checked, and building their documents is slower. The
/// logger isn't available in the isolate, so a content that can't be decoded isn't logged.
String _richTextContent(RichTextNote note) {
  try {
    final operations = jsonDecode(note.content) as List;

    return operations.map((operation) {
      final insert = (operation as Map)['insert'];

      // An embedded object, such as a horizontal rule, separates the texts around it
      return insert is String ? insert : '\n';
    }).join();
  } catch (_) {
    return note.content;
  }
}
