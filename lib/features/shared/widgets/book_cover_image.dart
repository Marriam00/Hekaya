import 'package:flutter/material.dart';

import '../../../data/repositories/repository_scope.dart';

class BookCoverImage extends StatefulWidget {
  const BookCoverImage({super.key, required this.reference, this.title});

  final String reference;
  final String? title;

  @override
  State<BookCoverImage> createState() => _BookCoverImageState();
}

class _BookCoverImageState extends State<BookCoverImage> {
  String? _url;
  bool _loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(covariant BookCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reference != widget.reference) _load();
  }

  Future<void> _load() async {
    if (widget.reference.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (widget.reference.startsWith('http://') ||
        widget.reference.startsWith('https://')) {
      if (mounted) {
        setState(() {
          _url = widget.reference;
          _loading = false;
        });
      }
      return;
    }
    final service = RepositoryScope.of(context).imageStorage;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final url = await service.createSignedUrl(
        bucket: 'book-covers',
        path: widget.reference,
      );
      if (mounted) {
        setState(() {
          _url = url;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _fallback() => Container(
    color: const Color(0xFFF1EDE7),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(8),
    child: Text(
      widget.title?.isNotEmpty == true ? widget.title! : 'Book',
      textAlign: TextAlign.center,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Color(0xFF3A342F),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const ColoredBox(color: Color(0xFFF1EDE7));
    if (_url == null) return _fallback();
    return Image.network(
      _url!,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => _fallback(),
    );
  }
}
