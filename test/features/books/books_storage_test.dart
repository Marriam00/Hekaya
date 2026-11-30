import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hekaya/core/services/image_storage_service.dart';
import 'package:hekaya/data/models.dart';
import 'package:hekaya/data/repositories/hekaya_repositories.dart';
import 'package:hekaya/data/repositories/mock_books_repository.dart';
import 'package:hekaya/features/library/my_library_screen.dart';
import 'package:hekaya/features/shared/widgets/book_cover_image.dart';
import 'package:hekaya/features/home/home_screen.dart';
import 'package:hekaya/features/discover/discover_screen.dart';

import '../../helpers/test_app.dart';

class _FakeImageStorage implements ImageStorageService {
  bool uploadFailed = true;

  @override
  Future<PickedImage?> pickImage() async => null;

  @override
  Future<String> upload({
    required String bucket,
    required String path,
    required Uint8List bytes,
  }) async {
    if (uploadFailed) throw StateError('Upload failed');
    return path;
  }

  @override
  Future<String> createSignedUrl({
    required String bucket,
    required String path,
  }) async {
    throw StateError('Signed URL failed');
  }

  @override
  Future<void> delete({required String bucket, required String path}) async {}
}

class _UnmodifiableBooksRepository extends MockBooksRepository {
  _UnmodifiableBooksRepository(List<Book> books)
    : super(
        books: books,
        notes: const [],
        defaultVisibility: BookVisibility.public,
      );

  @override
  List<Book> get books => List.unmodifiable(super.books);
}

void main() {
  testWidgets('library shows a real empty state', (tester) async {
    final seed = HekayaRepositories.mock();
    final repositories = HekayaRepositories(
      books: MockBooksRepository(
        books: const [],
        notes: const [],
        defaultVisibility: BookVisibility.public,
      ),
      lending: seed.lending,
      posts: seed.posts,
      profiles: seed.profiles,
    );

    await tester.pumpWidget(
      repositoryTestApp(
        repositories: repositories,
        home: Scaffold(
          body: MyLibraryScreen(
            onAddBook: () {},
            onOpenBook: (_) {},
            onEditBook: (_) {},
            onOpenProfile: () {},
          ),
        ),
      ),
    );

    expect(find.text('No books yet. Add your first book.'), findsOneWidget);
  });

  testWidgets('signed URL failure falls back to the book title', (
    tester,
  ) async {
    final seed = HekayaRepositories.mock();
    final storage = _FakeImageStorage();
    final repositories = HekayaRepositories(
      books: seed.books,
      lending: seed.lending,
      posts: seed.posts,
      profiles: seed.profiles,
      imageStorage: storage,
    );

    await tester.pumpWidget(
      repositoryTestApp(
        repositories: repositories,
        home: const Scaffold(
          body: BookCoverImage(
            reference: 'user/book.jpg',
            title: 'Fallback title',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Fallback title'), findsOneWidget);
  });

  testWidgets('home, library and discover handle unmodifiable books', (
    tester,
  ) async {
    final seed = HekayaRepositories.mock();
    final now = DateTime.now();
    final booksRepository = _UnmodifiableBooksRepository([
      Book(
        id: 'own-1',
        ownerId: seed.profiles.currentProfileId,
        title: 'Own Book',
        author: 'Author',
        coverUrl: '',
        description: '',
        genre: 'Fiction',
        visibility: BookVisibility.public,
        allowLending: false,
        readingStatus: ReadingStatus.reading,
        createdAt: now,
      ),
      Book(
        id: 'member-1',
        ownerId: 'karim',
        title: 'Member Book',
        author: 'Author',
        coverUrl: '',
        description: '',
        genre: 'Fiction',
        visibility: BookVisibility.public,
        allowLending: true,
        readingStatus: ReadingStatus.toRead,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
    final repositories = HekayaRepositories(
      books: booksRepository,
      lending: seed.lending,
      posts: seed.posts,
      profiles: seed.profiles,
    );

    await tester.pumpWidget(
      repositoryTestApp(
        repositories: repositories,
        home: Scaffold(
          body: HomeScreen(
            onViewLibrary: () {},
            onBookDetails: (_) {},
            onBorrowingLending: () {},
            onPostDetails: (_) {},
            onDiscover: () {},
            onOpenProfile: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      repositoryTestApp(
        repositories: repositories,
        home: Scaffold(
          body: MyLibraryScreen(
            onAddBook: () {},
            onOpenBook: (_) {},
            onEditBook: (_) {},
            onOpenProfile: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      repositoryTestApp(
        repositories: repositories,
        home: Scaffold(
          body: DiscoverScreen(onOpenProfile: () {}, onOpenMember: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
