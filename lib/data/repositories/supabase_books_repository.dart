import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'books_repository.dart';

class SupabaseBooksRepository extends BooksRepository {
  SupabaseBooksRepository({
    required SupabaseClient client,
    required List<Book> mockMemberBooks,
  }) : _client = client,
       _memberBooks = List.of(mockMemberBooks) {
    _subscription = client.auth.onAuthStateChange.listen((event) {
      final user = event.session?.user;
      if (user == null) {
        clear();
      } else {
        unawaited(reload());
      }
    });
    final user = client.auth.currentUser;
    if (user != null) unawaited(reload());
  }

  final SupabaseClient _client;
  final List<Book> _memberBooks;
  final Map<String, Book> _ownBooks = {};
  final Map<String, BookNote> _notes = {};
  StreamSubscription<AuthState>? _subscription;
  int _loadVersion = 0;

  @override
  bool isLoading = false;
  @override
  Object? loadError;
  @override
  BookVisibility defaultVisibility = BookVisibility.public;

  @override
List<Book> get books {
  final all = <Book>[..._ownBooks.values, ..._memberBooks]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return List.unmodifiable(all);
}
  @override
  List<BookNote> get notes => List.unmodifiable(_notes.values);

  @override
  Book? findBook(String id) {
    final own = _ownBooks[id];
    if (own != null) return own;
    for (final book in _memberBooks) {
      if (book.id == id) return book;
    }
    return null;
  }

  @override
  List<BookNote> notesFor(String bookId) =>
      List.unmodifiable(_notes.values.where((note) => note.bookId == bookId));

  @override
  Future<void> reload() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      clear();
      return;
    }
    final version = ++_loadVersion;
    isLoading = true;
    loadError = null;
    notifyListeners();
    try {
      final profile = await _client
          .from('profiles')
          .select('default_book_visibility')
          .eq('id', user.id)
          .maybeSingle();
      if (profile != null) {
        defaultVisibility = profile['default_book_visibility'] == 'private'
            ? BookVisibility.private
            : BookVisibility.public;
      }
      final rows = await _client
          .from('books')
          .select(
            'id, owner_id, title, author, cover_url, description, genre, '
            'visibility, reading_status, allow_lending, created_at',
          )
          .eq('owner_id', user.id)
          .order('created_at', ascending: false);
      if (version != _loadVersion) return;
      _ownBooks.clear();
      for (final row in rows) {
        final book = _fromRow(row);
        _ownBooks[book.id] = book;
      }
      if (_ownBooks.isNotEmpty) {
        final noteRows = await _client
            .from('book_notes')
            .select('id, book_id, owner_id, content, updated_at')
            .eq('owner_id', user.id)
            .inFilter('book_id', _ownBooks.keys.toList());
        if (version != _loadVersion) return;
        _notes.clear();
        for (final row in noteRows) {
          final map = row;
          _notes[map['book_id'] as String] = BookNote(
            id: map['id'] as String,
            bookId: map['book_id'] as String,
            content: map['content'] as String? ?? '',
          );
        }
      } else {
        _notes.clear();
      }
      isLoading = false;
      notifyListeners();
    } catch (_) {
      if (version != _loadVersion) return;
      isLoading = false;
      loadError = StateError('Could not load your books. Please try again.');
      notifyListeners();
    }
  }

  void clear() {
    _loadVersion++;
    isLoading = false;
    loadError = null;
    _ownBooks.clear();
    _notes.clear();
    notifyListeners();
  }

  @override
  Future<void> saveBook(Book book, {required String privateNote}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Please sign in again.');
    final row = {
      'title': book.title,
      'author': book.author,
      'cover_url': book.coverUrl,
      'description': book.description,
      'genre': book.genre,
      'visibility': book.visibility == BookVisibility.public
          ? 'public'
          : 'private',
      'reading_status': _readingStatus(book.readingStatus),
      'allow_lending': book.allowLending,
    };
    final existing = _ownBooks.containsKey(book.id);
    if (existing) {
      await _client.from('books').update(row).eq('id', book.id);
    } else {
      await _client.from('books').insert({
        'id': book.id,
        'owner_id': user.id,
        ...row,
      });
    }
    await _saveNote(book.id, user.id, privateNote);
    _ownBooks[book.id] = book;
    notifyListeners();
  }

  Future<void> _saveNote(String bookId, String ownerId, String content) async {
    final trimmed = content.trim();
    final existing = await _client
        .from('book_notes')
        .select('id')
        .eq('book_id', bookId)
        .eq('owner_id', ownerId)
        .maybeSingle();
    if (existing == null) {
      if (trimmed.isEmpty) return;
      final inserted = await _client
          .from('book_notes')
          .insert({'book_id': bookId, 'owner_id': ownerId, 'content': trimmed})
          .select('id')
          .single();
      _notes[bookId] = BookNote(
        id: inserted['id'] as String,
        bookId: bookId,
        content: trimmed,
      );
    } else {
      if (trimmed.isEmpty) {
        await _client
            .from('book_notes')
            .delete()
            .eq('id', existing['id'] as String);
        _notes.remove(bookId);
      } else {
        await _client
            .from('book_notes')
            .update({'content': trimmed})
            .eq('id', existing['id'] as String);
        _notes[bookId] = BookNote(
          id: existing['id'] as String,
          bookId: bookId,
          content: trimmed,
        );
      }
    }
  }

  @override
  Future<void> setCoverUrl(String bookId, String coverUrl) async {
    await _client
        .from('books')
        .update({'cover_url': coverUrl})
        .eq('id', bookId);
    final book = _ownBooks[bookId];
    if (book != null) _ownBooks[bookId] = book.copyWith(coverUrl: coverUrl);
    notifyListeners();
  }

  @override
  Future<void> setVisibility(String bookId, BookVisibility visibility) async {
    final allowed = visibility == BookVisibility.public;
    await _client
        .from('books')
        .update({
          'visibility': allowed ? 'public' : 'private',
          'allow_lending': allowed
              ? _ownBooks[bookId]?.allowLending ?? false
              : false,
        })
        .eq('id', bookId);
    final book = _ownBooks[bookId];
    if (book != null) {
      _ownBooks[bookId] = book.copyWith(
        visibility: visibility,
        allowLending: allowed ? book.allowLending : false,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> setAllowLending(String bookId, bool allowed) async {
    await _client
        .from('books')
        .update({'allow_lending': allowed})
        .eq('id', bookId);
    final book = _ownBooks[bookId];
    if (book != null) _ownBooks[bookId] = book.copyWith(allowLending: allowed);
    notifyListeners();
  }

  @override
  Future<void> setPublicBookLending(String ownerId, bool allowed) async {}

  @override
  Future<void> setDefaultVisibility(BookVisibility visibility) async {
    defaultVisibility = visibility;
    notifyListeners();
  }

  @override
  Future<void> deleteBook(String bookId) async {
    try {
      await _client.from('books').delete().eq('id', bookId);
    } catch (_) {
      throw StateError("This book is on loan and can't be deleted yet.");
    }
    _ownBooks.remove(bookId);
    _notes.remove(bookId);
    notifyListeners();
  }

  Book _fromRow(Map<String, dynamic> row) {
    return Book(
      id: row['id'] as String,
      ownerId: row['owner_id'] as String,
      title: row['title'] as String,
      author: row['author'] as String,
      coverUrl: row['cover_url'] as String? ?? '',
      description: row['description'] as String? ?? '',
      genre: row['genre'] as String? ?? 'Fiction',
      visibility: row['visibility'] == 'private'
          ? BookVisibility.private
          : BookVisibility.public,
      allowLending: row['allow_lending'] as bool? ?? false,
      readingStatus: _readStatus(row['reading_status'] as String?),
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  String _readingStatus(ReadingStatus status) => switch (status) {
    ReadingStatus.reading => 'reading',
    ReadingStatus.finished => 'finished',
    ReadingStatus.toRead => 'to_read',
  };

  ReadingStatus _readStatus(String? value) => switch (value) {
    'reading' => ReadingStatus.reading,
    'finished' => ReadingStatus.finished,
    _ => ReadingStatus.toRead,
  };

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
