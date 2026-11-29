/// Petits graphiques dessinés à la main (aucune bibliothèque supplémentaire).
/// Montants en agorot.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

String compactAmount(int agorot) {
  final v = agorot / 100;
  final a = v.abs();
  String s;
  if (a >= 1000000) {
    s = '${(v / 1000000).toStringAsFixed(1)}M';
  } else if (a >= 10000) {
    s = '${(v / 1000).toStringAsFixed(0)}K';
  } else if (a >= 1000) {
    s = '${(v / 1000).toStringAsFixed(1)}K';
  } else {
    s = v.toStringAsFixed(0);
  }
  return s.replaceAll('.0K', 'K').replaceAll('.0M', 'M');
}

String roundAmount(int agorot) {
  final v = (agorot / 100).round();
  final neg = v < 0;
  final digits = v.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(',');
    b.write(digits[i]);
  }
  return '${neg ? '-' : ''}$b ₪';
}

double niceStep(double maxv, [int ticks = 4]) {
  if (maxv <= 0) return 1;
  final raw = maxv / ticks;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final m in [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (raw <= m * mag) return m * mag;
  }
  return 10 * mag;
}

void _text(Canvas c, String s, Offset at, TextStyle st, {double ax = 0, double ay = 0.5, bool rtl = true}) {
  final tp = TextPainter(
      text: TextSpan(text: s, style: st), textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, maxLines: 1)
    ..layout();
  tp.paint(c, Offset(at.dx - tp.width * ax, at.dy - tp.height * ay));
}

/// Légende : carrés de couleur + noms.
class ChartLegend extends StatelessWidget {
  const ChartLegend(this.items, {super.key});
  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, runSpacing: 4, children: [
        for (final (name, color) in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            HText(name, style: const TextStyle(fontSize: 12)),
          ]),
      ]);
}

// --------------------------------------------------------------- anneau
class DonutChart extends StatelessWidget {
  const DonutChart(this.items, {super.key, this.size = 170, this.centerTitle = ''});
  final List<(String, int, Color)> items;
  final double size;
  final String centerTitle;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final total = items.fold<int>(0, (s, e) => s + math.max(e.$2, 0));
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: Size.square(size), painter: _DonutPainter(items, p)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          if (centerTitle.isNotEmpty) HText(centerTitle, style: TextStyle(fontSize: 12, color: p.muted)),
          Text(roundAmount(total), textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ]),
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.items, this.p);
  final List<(String, int, Color)> items;
  final Pal p;

  @override
  void paint(Canvas canvas, Size size) {
    const ring = 26.0;
    final rect = Rect.fromLTWH(ring / 2, ring / 2, size.width - ring, size.height - ring);
    final total = items.fold<int>(0, (s, e) => s + math.max(e.$2, 0));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ring;
    if (total <= 0) {
      canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = p.grid);
      return;
    }
    var start = -math.pi / 2;
    for (final (_, v, color) in items) {
      if (v <= 0) continue;
      final sweep = 2 * math.pi * v / total;
      canvas.drawArc(rect, start, math.max(sweep - 0.015, 0.001), false, paint..color = color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

// ---------------------------------------------------- barres horizontales
class HBarList extends StatelessWidget {
  const HBarList(this.items, {super.key});
  final List<(String, int, Color)> items;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final maxv = items.fold<int>(1, (m, e) => math.max(m, e.$2));
    return Column(children: [
      for (final (name, v, color) in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 110, child: HText(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(children: [
                  Container(height: 14, color: p.grid),
                  FractionallySizedBox(
                    widthFactor: (math.max(v, 0) / maxv).clamp(0.01, 1.0),
                    child: Container(height: 14, color: color),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
                width: 78,
                child: Text(roundAmount(v), textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12))),
          ]),
        ),
    ]);
  }
}

// ------------------------------------------------------- colonnes + courbe
class ColumnsChart extends StatelessWidget {
  const ColumnsChart({super.key, required this.labels, required this.series, this.line, this.height = 220});
  final List<String> labels;
  final List<(String, List<int>, Color)> series;
  final (String, List<int>, Color)? line;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final legend = [for (final (n, _, c) in series) (n, c), if (line != null) (line!.$1, line!.$3)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChartLegend(legend),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, cons) {
        final w = math.max(cons.maxWidth, 56.0 + labels.length * 46.0);
        final chart = CustomPaint(size: Size(w, height), painter: _ColumnsPainter(labels, series, line, p));
        return w > cons.maxWidth
            ? SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: chart)
            : chart;
      }),
    ]);
  }
}

class _Axis {
  _Axis(List<int> values, this.top, this.bottom, double h) {
    final vmax = values.fold<int>(0, (a, b) => math.max(a, b)).toDouble();
    final vmin = values.fold<int>(0, (a, b) => math.min(a, b)).toDouble();
    step = niceStep(math.max(math.max(vmax, -vmin), 1));
    hi = vmax > 0 ? step * (vmax / step).ceil() : step;
    lo = vmin < 0 ? step * (vmin / step).floor() : 0;
    ph = h - top - bottom;
  }
  final double top, bottom;
  late double step, hi, lo, ph;
  double y(num v) => top + ph * (hi - v) / (hi - lo);

  void draw(Canvas c, double left, double right, Pal p) {
    final grid = Paint()..strokeWidth = 1;
    for (var v = lo; v <= hi + 1e-6; v += step) {
      final yy = y(v);
      c.drawLine(Offset(left, yy), Offset(right, yy), grid..color = v == 0 ? p.muted : p.grid);
      _text(c, compactAmount(v.round()), Offset(left - 6, yy), TextStyle(fontSize: 10, color: p.muted),
          ax: 1, rtl: false);
    }
  }
}

class _ColumnsPainter extends CustomPainter {
  _ColumnsPainter(this.labels, this.series, this.line, this.p);
  final List<String> labels;
  final List<(String, List<int>, Color)> series;
  final (String, List<int>, Color)? line;
  final Pal p;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 46.0, right = 6.0;
    final all = [for (final s in series) ...s.$2, if (line != null) ...line!.$2];
    final ax = _Axis(all, 8, 26, size.height);
    ax.draw(canvas, left, size.width - right, p);
    final n = math.max(1, labels.length);
    final slot = (size.width - left - right) / n;
    final ns = math.max(1, series.length);
    final bw = math.min(18.0, slot * 0.75 / ns);
    final paint = Paint();
    for (var i = 0; i < labels.length; i++) {
      final x0 = left + i * slot + (slot - bw * ns) / 2;
      for (var j = 0; j < series.length; j++) {
        final v = series[j].$2[i];
        if (v == 0) continue;
        final a = ax.y(0), b = ax.y(v);
        canvas.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTRB(x0 + j * bw, math.min(a, b), x0 + (j + 1) * bw - 2, math.max(a, b)),
                topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
            paint..color = series[j].$3);
      }
      _text(canvas, labels[i], Offset(left + i * slot + slot / 2, size.height - 12),
          TextStyle(fontSize: 10, color: p.muted), ax: 0.5);
    }
    final l = line;
    if (l != null && l.$2.isNotEmpty) {
      final pts = [for (var i = 0; i < l.$2.length; i++) Offset(left + i * slot + slot / 2, ax.y(l.$2[i]))];
      final stroke = Paint()
        ..color = l.$3
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      if (pts.length > 1) canvas.drawPath(Path()..addPolygon(pts, false), stroke);
      for (final pt in pts) {
        canvas.drawCircle(pt, 3.5, Paint()..color = p.card);
        canvas.drawCircle(pt, 3.5, stroke..strokeWidth = 2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ColumnsPainter old) => true;
}

// ------------------------------------------------------- courbe avec surface
class AreaLineChart extends StatelessWidget {
  const AreaLineChart({super.key, required this.labels, required this.values, required this.color, this.height = 200});
  final List<String> labels;
  final List<int> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return LayoutBuilder(builder: (context, cons) {
      final w = math.max(cons.maxWidth, 56.0 + labels.length * 46.0);
      final chart = CustomPaint(size: Size(w, height), painter: _AreaPainter(labels, values, color, p));
      return w > cons.maxWidth
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: chart)
          : chart;
    });
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter(this.labels, this.values, this.color, this.p);
  final List<String> labels;
  final List<int> values;
  final Color color;
  final Pal p;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 46.0, right = 6.0;
    final ax = _Axis(values, 22, 26, size.height);
    ax.draw(canvas, left, size.width - right, p);
    final n = math.max(1, values.length);
    final slot = (size.width - left - right) / n;
    final pts = [for (var i = 0; i < values.length; i++) Offset(left + i * slot + slot / 2, ax.y(values[i]))];
    if (pts.length > 1) {
      final area = Path()..moveTo(pts.first.dx, ax.y(0));
      for (final pt in pts) {
        area.lineTo(pt.dx, pt.dy);
      }
      area
        ..lineTo(pts.last.dx, ax.y(0))
        ..close();
      canvas.drawPath(area, Paint()..color = p.soft);
      canvas.drawPath(
          Path()..addPolygon(pts, false),
          Paint()
            ..color = color
            ..strokeWidth = 2.5
            ..style = PaintingStyle.stroke);
    }
    for (final pt in pts) {
      canvas.drawCircle(pt, 3.5, Paint()..color = p.card);
      canvas.drawCircle(
          pt,
          3.5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
    for (var i = 0; i < labels.length; i++) {
      _text(canvas, labels[i], Offset(left + i * slot + slot / 2, size.height - 12),
          TextStyle(fontSize: 10, color: p.muted), ax: 0.5);
    }
    if (pts.isNotEmpty) {
      _text(canvas, roundAmount(values.last), pts.last.translate(0, -14),
          TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: p.text), ax: pts.last.dx > size.width - 60 ? 1 : 0.5,
          rtl: false);
    }
  }

  @override
  bool shouldRepaint(covariant _AreaPainter old) => true;
}

// ------------------------------------------------------- barre « dépensé / reste »
class SpendProgress extends StatelessWidget {
  const SpendProgress({super.key, required this.used, required this.total, required this.usedLabel, required this.leftLabel});
  final int used;
  final int total;
  final String usedLabel;
  final String leftLabel;

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final frac = total <= 0 ? 0.0 : used / total;
    final left = total - used;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        HText('$usedLabel ${total > 0 ? '${(frac * 100).round()}%' : '—'}'),
        const Spacer(),
        HText('$leftLabel: ', style: TextStyle(color: p.muted)),
        Text(roundAmount(left), textDirection: TextDirection.ltr,
            style: TextStyle(color: left < 0 ? p.red : p.green, fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: frac.clamp(0.0, 1.0),
          minHeight: 12,
          backgroundColor: p.grid,
          color: frac > 1 ? p.red : p.accent,
        ),
      ),
    ]);
  }
}
