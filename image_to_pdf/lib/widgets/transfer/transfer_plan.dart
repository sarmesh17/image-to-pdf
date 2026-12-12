import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../forge/document_sheet.dart';

/// What a cursor is doing during one step of its plan.
enum Move {
  /// Flying in from off screen.
  enter,

  /// Scrubbing a tile off the image on the left.
  erase,

  /// Carrying the erased piece across to the PDF.
  carry,

  /// Painting the piece onto the PDF on the right.
  paint,

  /// Going back to the image for the next tile.
  back,

  /// Waiting next to the PDF once its row is done.
  gather,
}

@immutable
class CrewStep {
  const CrewStep(
    this.move,
    this.start,
    this.end, {
    this.col = -1,
    this.next = -1,
  });

  final Move move;
  final double start;
  final double end;

  /// Tile column this step works on; for [Move.back], the one it left.
  final int col;

  /// For [Move.back]: the column it is heading to.
  final int next;

  double progress(double t) => ((t - start) / (end - start)).clamp(0.0, 1.0);
}

/// The image is cut into a grid of tiles. Each cursor owns one row and
/// moves it tile by tile: erase on the left, carry, paint on the right.
/// Cursors start a little apart, so at any moment some are erasing, some
/// carrying and some painting.
///
/// Time is in abstract units; [length] is when the last cursor is done.
class CrewPlan {
  CrewPlan({required this.rows, required this.cols, this.stagger = 0.32}) {
    for (var row = 0; row < rows; row++) {
      var t = row * stagger;
      final steps = <CrewStep>[];
      void add(Move move, double duration, {int col = -1, int next = -1}) {
        steps.add(CrewStep(move, t, t + duration, col: col, next: next));
        t += duration;
      }

      // Alternate rows sweep in opposite directions.
      final order = row.isEven
          ? [for (var c = 0; c < cols; c++) c]
          : [for (var c = cols - 1; c >= 0; c--) c];
      add(Move.enter, 0.7);
      for (var k = 0; k < order.length; k++) {
        add(Move.erase, 1.0, col: order[k]);
        add(Move.carry, 0.75, col: order[k]);
        add(Move.paint, 1.0, col: order[k]);
        if (k < order.length - 1) {
          add(Move.back, 0.6, col: order[k], next: order[k + 1]);
        }
      }
      add(Move.gather, 0.6, col: order.last);
      _plans.add(steps);
    }
    length = _plans.map((p) => p.last.end).reduce(math.max);
  }

  final int rows;
  final int cols;
  final double stagger;
  final List<List<CrewStep>> _plans = [];
  late final double length;

  int get crewSize => rows;

  /// The column cursor [row] starts on.
  int firstCol(int row) => row.isEven ? 0 : cols - 1;

  /// The step cursor [row] is on at time [t].
  CrewStep stepAt(int row, double t) {
    final plan = _plans[row];
    for (final step in plan) {
      if (t < step.end) return step;
    }
    return plan.last;
  }

  CrewStep _find(int row, int col, Move move) =>
      _plans[row].firstWhere((s) => s.move == move && s.col == col);

  /// 0 to 1: how much of tile (row, col) is gone from the image.
  double erased(int row, int col, double t) =>
      _find(row, col, Move.erase).progress(t);

  /// 0 to 1: how much of tile (row, col) is on the PDF.
  double painted(int row, int col, double t) =>
      _find(row, col, Move.paint).progress(t);

  /// True once cursor [row] has painted its whole row.
  bool rowDone(int row, double t) => t >= _plans[row].last.start;
}

/// Where everything sits on the stage.
class TransferLayout {
  TransferLayout(this.stage, {required this.rows, required this.cols}) {
    final gap = stage.width * 0.1;
    sheetWidth = math
        .min(
          (stage.width - gap) / 2 - stage.width * 0.05,
          stage.height * 0.62 / 1.32,
        )
        .clamp(110.0, 260.0);
    sheetHeight = DocumentSheet.heightFor(sheetWidth);
    final content = DocumentSheet.contentRect(sheetWidth);
    final center = stage.center(Offset.zero);

    rightSheet = Rect.fromCenter(
      center: Offset(center.dx + gap / 2 + sheetWidth / 2, center.dy),
      width: sheetWidth,
      height: sheetHeight,
    );
    rightContent = content.shift(rightSheet.topLeft);

    // The image card holds exactly the PDF's content size plus a border, so
    // every tile is the same shape on both sides.
    leftCard = Rect.fromCenter(
      center: Offset(center.dx - gap / 2 - sheetWidth / 2, center.dy),
      width: content.width + border * 2,
      height: content.height + border * 2,
    );
    leftContent = leftCard.deflate(border);
  }

  static const border = 6.0;

  /// Each tile is scrubbed in this many back-and-forth passes.
  static const passes = 2;

  final Size stage;
  final int rows;
  final int cols;
  late final double sheetWidth;
  late final double sheetHeight;
  late final Rect leftCard;
  late final Rect leftContent;
  late final Rect rightSheet;
  late final Rect rightContent;

  double get cursorScale => (sheetWidth / 140).clamp(0.85, 1.25);

  Rect tile(Rect content, int row, int col) => Rect.fromLTWH(
    content.left + content.width * col / cols,
    content.top + content.height * row / rows,
    content.width / cols,
    content.height / rows,
  );

  /// The cursor tip while scrubbing [tile]: left to right on the first
  /// pass, right to left on the second.
  Offset scrub(Rect tile, double t) {
    final k = math.min((t * passes).floor(), passes - 1);
    final f = (t * passes - k).clamp(0.0, 1.0);
    final y = tile.top + tile.height * (k + 0.5) / passes;
    final x = k.isEven
        ? tile.left + tile.width * f
        : tile.right - tile.width * f;
    return Offset(x, y);
  }

  /// The parts of [tile] already scrubbed at [t].
  List<Rect> scrubbed(Rect tile, double t) {
    if (t <= 0) return const [];
    if (t >= 1) return [tile];
    final band = tile.height / passes;
    final k = math.min((t * passes).floor(), passes - 1);
    final f = t * passes - k;
    return [
      for (var i = 0; i < k; i++)
        Rect.fromLTWH(tile.left, tile.top + band * i, tile.width, band),
      k.isEven
          ? Rect.fromLTWH(tile.left, tile.top + band * k, tile.width * f, band)
          : Rect.fromLTWH(
              tile.right - tile.width * f,
              tile.top + band * k,
              tile.width * f,
              band,
            ),
    ];
  }

  /// Where cursor [row] waits on the PDF once its work is done. Kept far
  /// enough from the right edge for its name tag.
  Offset gatherPoint(int row, int crew) {
    final a = -math.pi / 2 + (row + 0.5) * 2 * math.pi / crew;
    final p =
        rightSheet.center +
        Offset(
          math.cos(a) * sheetWidth * 0.44 - sheetWidth * 0.06,
          math.sin(a) * sheetHeight * 0.38,
        );
    return Offset(math.min(p.dx, stage.width - 80), p.dy);
  }

  /// Off-screen point cursor [row] flies in from.
  Offset spawnPoint(int row, int crew) {
    final a = math.pi * 0.7 + row * (math.pi * 1.6) / math.max(1, crew - 1);
    return stage.center(Offset.zero) +
        Offset.fromDirection(a, stage.longestSide * 0.75);
  }
}

Offset quadratic(Offset a, Offset control, Offset b, double t) {
  final u = 1 - t;
  return a * (u * u) + control * (2 * u * t) + b * (t * t);
}
