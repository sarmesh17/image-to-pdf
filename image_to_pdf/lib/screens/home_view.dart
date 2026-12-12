import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/app_palette.dart';
import '../models/pdf_entry.dart';
import '../services/file_actions.dart';
import '../widgets/glass/entrance.dart';
import '../widgets/glass/glass_background.dart';
import '../widgets/glass/glass_card.dart';
import '../widgets/glass/paper_thumb.dart';

/// How the home screen looks, without its loading logic: the header, the
/// two ways to start (camera and gallery) and the recent PDFs.
class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.pdfs,
    required this.onCamera,
    required this.onGallery,
    required this.onOpen,
    required this.onShare,
    required this.onDelete,
    this.onDownload,
    this.onAsk,
    this.onRefresh,
    this.loading = false,
    this.cameraArtKey,
    this.galleryArtKey,
  });

  final List<PdfEntry> pdfs;
  final VoidCallback onCamera;
  final VoidCallback onGallery;

  /// The drawings on the camera and gallery cards: new photos fly out of
  /// them on the way to the editor.
  final GlobalKey? cameraArtKey;
  final GlobalKey? galleryArtKey;
  final ValueChanged<PdfEntry> onOpen;
  final ValueChanged<PdfEntry> onShare;
  final ValueChanged<PdfEntry> onDelete;

  /// Null where saving to Downloads isn't supported.
  final ValueChanged<PdfEntry>? onDownload;

  /// Opens the Ask AI chat. Null hides it from the menu.
  final ValueChanged<PdfEntry>? onAsk;

  /// Pull down to reload the list.
  final RefreshCallback? onRefresh;
  final bool loading;

  /// Only the first few tiles slide in; the rest are there when scrolled to.
  static const _animatedTiles = 8;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    Widget list = CustomScrollView(
      // Pull to refresh works even when the list is short.
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(child: Entrance(child: _Header())),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Entrance(
              delay: const Duration(milliseconds: 80),
              child: SizedBox(
                height: 172,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CameraCard(onTap: onCamera, artKey: cameraArtKey),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _GalleryCard(
                        onTap: onGallery,
                        artKey: galleryArtKey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 12),
          sliver: SliverToBoxAdapter(
            child: Entrance(
              delay: const Duration(milliseconds: 160),
              child: _SectionTitle(count: loading ? null : pdfs.length),
            ),
          ),
        ),
        if (loading)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: CircularProgressIndicator(color: palette.accent),
              ),
            ),
          )
        else if (pdfs.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 32 + bottomInset),
            sliver: const SliverToBoxAdapter(
              child: Entrance(
                delay: Duration(milliseconds: 200),
                child: _EmptyCard(),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 32 + bottomInset),
            sliver: SliverList.separated(
              itemCount: pdfs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final tile = _PdfTile(
                  key: ValueKey(pdfs[i].file.path),
                  entry: pdfs[i],
                  onOpen: onOpen,
                  onShare: onShare,
                  onDownload: onDownload,
                  onAsk: onAsk,
                  onDelete: onDelete,
                );
                if (i >= _animatedTiles) return tile;
                return Entrance(
                  key: ValueKey('in ${pdfs[i].file.path}'),
                  delay: Duration(milliseconds: 200 + 50 * i),
                  child: tile,
                );
              },
            ),
          ),
      ],
    );
    final refresh = onRefresh;
    if (refresh != null) {
      list = RefreshIndicator(
        onRefresh: refresh,
        color: palette.accent,
        backgroundColor: palette.surface,
        child: list,
      );
    }
    return GlassBackground(
      child: BackdropGroup(child: SafeArea(bottom: false, child: list)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.heroTop, palette.heroBottom],
                ),
              ),
              child: Icon(
                Icons.description_rounded,
                size: 19,
                color: palette.onHero,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Image to PDF',
              style: TextStyle(
                color: palette.text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Photos in.\n'),
              TextSpan(
                text: 'PDFs out.',
                style: TextStyle(color: palette.accent),
              ),
            ],
          ),
          style: TextStyle(
            color: palette.text,
            fontSize: 36,
            height: 1.08,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Scan a page or pick images. We do the rest.',
          style: TextStyle(color: palette.textSoft, fontSize: 15),
        ),
      ],
    );
  }
}

/// The main action: a solid card in the hero colour.
class _CameraCard extends StatelessWidget {
  const _CameraCard({required this.onTap, this.artKey});

  final VoidCallback onTap;
  final GlobalKey? artKey;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return GlassCard(
      onTap: onTap,
      semanticLabel: 'Camera: scan a page',
      radius: 26,
      fill: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [palette.heroTop, palette.heroBottom],
      ),
      shadowColor: palette.heroGlow,
      child: _ActionContent(
        icon: Icons.photo_camera_rounded,
        chip: palette.heroChip,
        onChip: palette.onHeroChip,
        title: 'Camera',
        subtitle: 'Scan a page',
        text: palette.onHero,
        art: CustomPaint(
          key: artKey,
          size: const Size(62, 76),
          painter: _ScanFramePainter(
            palette.onHero.withValues(alpha: palette.isDark ? 0.2 : 0.16),
          ),
        ),
      ),
    );
  }
}

class _GalleryCard extends StatelessWidget {
  const _GalleryCard({required this.onTap, this.artKey});

  final VoidCallback onTap;
  final GlobalKey? artKey;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return GlassCard(
      onTap: onTap,
      semanticLabel: 'Gallery: pick images',
      radius: 26,
      child: _ActionContent(
        icon: Icons.photo_library_rounded,
        chip: palette.accent.withValues(alpha: 0.16),
        onChip: palette.accent,
        title: 'Gallery',
        subtitle: 'Pick images',
        text: palette.text,
        art: CustomPaint(
          key: artKey,
          size: const Size(70, 60),
          painter: _PhotosPainter(palette.text.withValues(alpha: 0.14)),
        ),
      ),
    );
  }
}

class _ActionContent extends StatelessWidget {
  const _ActionContent({
    required this.icon,
    required this.chip,
    required this.onChip,
    required this.title,
    required this.subtitle,
    required this.text,
    required this.art,
  });

  final IconData icon;
  final Color chip;
  final Color onChip;
  final String title;
  final String subtitle;
  final Color text;

  /// A line drawing in the bottom-right corner.
  final Widget art;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(right: -2, bottom: 0, child: art),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: chip,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 22, color: onChip),
                ),
                const Spacer(),
                Icon(
                  Icons.north_east_rounded,
                  size: 20,
                  color: text.withValues(alpha: 0.6),
                ),
              ],
            ),
            const Spacer(),
            Text(
              title,
              style: TextStyle(
                color: text,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                color: text.withValues(alpha: 0.78),
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final count = this.count;
    return Row(
      children: [
        Text(
          'Recent',
          style: TextStyle(
            color: palette.text,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        if (count != null && count > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: palette.text.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: palette.textSoft,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PdfTile extends StatelessWidget {
  const _PdfTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onShare,
    required this.onDownload,
    required this.onAsk,
    required this.onDelete,
  });

  final PdfEntry entry;
  final ValueChanged<PdfEntry> onOpen;
  final ValueChanged<PdfEntry> onShare;
  final ValueChanged<PdfEntry>? onDownload;
  final ValueChanged<PdfEntry>? onAsk;
  final ValueChanged<PdfEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final pages = entry.pageCount;
    final size = FileActions.sizeLabel(entry.sizeBytes);
    final download = onDownload;
    final ask = onAsk;
    return GlassCard(
      onTap: () => onOpen(entry),
      semanticLabel: 'Open ${entry.name}',
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        children: [
          PaperThumb(coverPath: entry.coverPath, pages: pages ?? 1),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  pages == null
                      ? size
                      : '$pages ${pages == 1 ? 'page' : 'pages'} · $size',
                  style: TextStyle(color: palette.textSoft, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  _when(entry.modified),
                  style: TextStyle(color: palette.textFaint, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => onShare(entry),
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share_rounded, size: 19),
            color: palette.textSoft,
            style: IconButton.styleFrom(
              backgroundColor: palette.text.withValues(alpha: 0.07),
              fixedSize: const Size(38, 38),
              minimumSize: const Size(38, 38),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: Icon(Icons.more_vert_rounded, color: palette.textSoft),
            onSelected: (value) {
              switch (value) {
                case 'open':
                  onOpen(entry);
                case 'ask':
                  ask?.call(entry);
                case 'download':
                  download?.call(entry);
                case 'delete':
                  onDelete(entry);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'open', child: Text('Open')),
              if (ask != null)
                const PopupMenuItem(value: 'ask', child: Text('Ask AI')),
              if (download != null)
                const PopupMenuItem(
                  value: 'download',
                  child: Text('Save to Downloads'),
                ),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }

  static String _when(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final time = DateFormat('h:mm a').format(date);
    if (day == today) return 'Today · $time';
    if (day == today.subtract(const Duration(days: 1))) {
      return 'Yesterday · $time';
    }
    return DateFormat('d MMM yyyy').format(date);
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      child: Column(
        children: [
          const PaperThumb(pages: 2, width: 54),
          const SizedBox(height: 16),
          Text(
            'No PDFs yet',
            style: TextStyle(
              color: palette.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Scan a page or pick images to make your first one.',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.textSoft, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Viewfinder corners with a scan line: "point the camera at a page".
class _ScanFramePainter extends CustomPainter {
  const _ScanFramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final l = w * 0.3;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(0, l)
        ..lineTo(0, 0)
        ..lineTo(l, 0)
        ..moveTo(w - l, 0)
        ..lineTo(w, 0)
        ..lineTo(w, l)
        ..moveTo(w, h - l)
        ..lineTo(w, h)
        ..lineTo(w - l, h)
        ..moveTo(l, h)
        ..lineTo(0, h)
        ..lineTo(0, h - l),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.18, h * 0.5),
      Offset(w * 0.82, h * 0.5),
      paint..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_ScanFramePainter old) => old.color != color;
}

/// Two photos, one tilted behind the other: "your pictures".
class _PhotosPainter extends CustomPainter {
  const _PhotosPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final frame = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.72, height: h * 0.66),
      const Radius.circular(6),
    );

    canvas.save();
    canvas.translate(w * 0.4, h * 0.42);
    canvas.rotate(-0.2);
    canvas.drawRRect(frame, paint);
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.58, h * 0.6);
    canvas.rotate(0.08);
    canvas.drawRRect(frame, paint);
    canvas.drawCircle(Offset(w * 0.14, -h * 0.12), w * 0.055, paint);
    canvas.drawPath(
      Path()
        ..moveTo(-w * 0.3, h * 0.24)
        ..lineTo(-w * 0.1, h * 0.02)
        ..lineTo(w * 0.04, h * 0.16)
        ..lineTo(w * 0.14, h * 0.07)
        ..lineTo(w * 0.3, h * 0.24),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PhotosPainter old) => old.color != color;
}
