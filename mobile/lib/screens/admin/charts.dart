import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../calc.dart';
import '../../models.dart';
import '../../theme.dart';

const _axis = TextStyle(fontSize: 10, color: Ox.lightGray);
const _tip = TextStyle(color: Ox.white, fontSize: 12, fontWeight: FontWeight.w700);

FlTitlesData _titles({
  required Widget Function(double, TitleMeta) bottom,
  String Function(double)? left,
  double leftSize = 42,
}) => FlTitlesData(
  topTitles: const AxisTitles(),
  rightTitles: const AxisTitles(),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: leftSize,
      getTitlesWidget: (v, m) => v == m.max || v == m.min
          ? const SizedBox.shrink()
          : Text(left?.call(v) ?? number(v.round()), style: _axis),
    ),
  ),
  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 22, getTitlesWidget: bottom)),
);

FlGridData get _grid => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => const FlLine(color: Ox.darkGray, strokeWidth: 1),
);

/// Producción por día en días seguidos (los días sin reporte quedan en cero),
/// con la meta como línea punteada explicada abajo de la gráfica.
class ProductionChart extends StatelessWidget {
  final List<DailyReport> reports;
  final int days;
  final int target;
  final String unit;

  /// Último día de la gráfica. Si no se da, es hoy.
  final DateTime? end;
  final double height;
  const ProductionChart({
    super.key,
    required this.reports,
    this.days = 14,
    this.target = 0,
    this.unit = 'incas',
    this.end,
    this.height = 190,
  });

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    final last = end == null ? today : dayOnly(end!);
    final dates = [for (var i = days - 1; i >= 0; i--) last.subtract(Duration(days: i))];
    final totals = {for (final d in dates) dateKey(d): 0};
    for (final r in reports) {
      final k = dateKey(r.date);
      if (totals.containsKey(k)) totals[k] = totals[k]! + r.units;
    }
    final values = dates.map((d) => totals[dateKey(d)]!.toDouble()).toList();
    final maxY = [...values, target.toDouble(), 10.0].reduce((a, b) => a > b ? a : b);
    final step = days <= 14 ? 2 : 3;
    final barWidth = days <= 14 ? 12.0 : 8.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              maxY: maxY * 1.15,
              gridData: _grid,
              borderData: FlBorderData(show: false),
              titlesData: _titles(
                leftSize: 36,
                bottom: (v, m) {
                  final i = v.toInt();
                  if (i < 0 || i >= dates.length || (dates.length - 1 - i) % step != 0) {
                    return const SizedBox.shrink();
                  }
                  final isToday = dates[i] == today;
                  return Text(
                    isToday ? 'Hoy' : '${dates[i].day}',
                    style: isToday ? _axis.copyWith(color: Ox.white, fontWeight: FontWeight.w700) : _axis,
                  );
                },
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  if (target > 0)
                    HorizontalLine(y: target.toDouble(), color: Ox.lightGray, strokeWidth: 1, dashArray: [4, 4]),
                ],
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => Ox.darkGray,
                  getTooltipItem: (g, _, r, _) => BarTooltipItem(
                    '${dates[g.x] == today ? 'Hoy (va en curso)' : fechaCorta(dates[g.x])}\n'
                    '${number(r.toY.round())} $unit',
                    _tip,
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < dates.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: values[i],
                        width: barWidth,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        color: Ox.yellow,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (target > 0) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: _Legend.dashed('Meta: ${number(target)} $unit por día'),
          ),
        ],
      ],
    );
  }
}

/// Ingresos vs costos por mes. Los meses proyectados van con relleno tenue y
/// contorno punteado, para que no se confundan con lo que ya pasó.
class MonthsChart extends StatelessWidget {
  final List<MonthFinance> months;
  const MonthsChart({super.key, required this.months});

  BarChartRodData _rod(double y, Color color, bool projected) => BarChartRodData(
    toY: y,
    width: 10,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
    color: projected ? color.withValues(alpha: 0.18) : color,
    borderSide: projected ? BorderSide(color: color, width: 1.2) : BorderSide.none,
    borderDashArray: projected ? [3, 2] : null,
  );

  @override
  Widget build(BuildContext context) {
    final maxY = [
      for (final m in months) ...[m.revenue, m.costs],
      100.0,
    ].reduce((a, b) => a > b ? a : b);
    final anyProjected = months.any((m) => m.projected);
    return Column(
      children: [
        SizedBox(
          height: 210,
          child: BarChart(
            BarChartData(
              maxY: maxY * 1.15,
              gridData: _grid,
              borderData: FlBorderData(show: false),
              titlesData: _titles(
                left: (v) => moneyShort(v),
                bottom: (v, m) {
                  final i = v.toInt();
                  if (i < 0 || i >= months.length) return const SizedBox.shrink();
                  return Text(mesCorto(months[i].month), style: _axis);
                },
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => Ox.darkGray,
                  getTooltipItem: (g, _, r, ri) {
                    final m = months[g.x];
                    return BarTooltipItem(
                      '${ri == 0 ? 'Ingresos' : 'Costos'}${m.projected ? ' (proyectado)' : ''}\n${money0(r.toY)}',
                      _tip,
                    );
                  },
                ),
              ),
              barGroups: [
                for (var i = 0; i < months.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      _rod(months[i].revenue, Ox.yellow, months[i].projected),
                      _rod(months[i].costs, Ox.lightGray, months[i].projected),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            const _Legend(Ox.yellow, 'Ingresos'),
            const _Legend(Ox.lightGray, 'Costos (planilla, gastos, impuestos)'),
            if (anyProjected) const _Legend.outlined('Proyectado'),
          ],
        ),
      ],
    );
  }
}

/// Utilidad acumulada: línea sólida en los meses que ya pasaron y punteada en
/// los proyectados.
class CumulativeProfitChart extends StatelessWidget {
  final List<MonthFinance> months;
  const CumulativeProfitChart({super.key, required this.months});

  static Color _tone(double v) => v >= 0 ? Ox.green : Ox.red;

  @override
  Widget build(BuildContext context) {
    var acc = 0.0;
    final spots = <FlSpot>[];
    for (var i = 0; i < months.length; i++) {
      acc += months[i].profit;
      spots.add(FlSpot(i.toDouble(), acc));
    }
    if (spots.isEmpty) return const SizedBox(height: 180);
    final firstProjected = months.indexWhere((m) => m.projected);
    // La parte real termina en el último mes real; la proyectada arranca ahí
    // mismo para que la línea no se corte.
    final realSpots = firstProjected == -1 ? spots : spots.sublist(0, firstProjected);
    final projSpots = firstProjected == -1
        ? <FlSpot>[]
        : spots.sublist(firstProjected == 0 ? 0 : firstProjected - 1);
    final ys = [...spots.map((s) => s.y), 0.0];
    final minY = ys.reduce((a, b) => a < b ? a : b);
    final maxY = ys.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY).abs() * 0.15 + 100;
    final bars = [
      if (realSpots.isNotEmpty)
        LineChartBarData(
          spots: realSpots,
          color: _tone(realSpots.last.y),
          barWidth: 2.5,
          dotData: const FlDotData(show: true),
          belowBarData: BarAreaData(show: true, color: _tone(realSpots.last.y).withValues(alpha: 0.08)),
        ),
      if (projSpots.isNotEmpty)
        LineChartBarData(
          spots: projSpots,
          color: _tone(projSpots.last.y).withValues(alpha: 0.75),
          barWidth: 2,
          dashArray: [5, 4],
          dotData: FlDotData(
            show: true,
            checkToShowDot: (s, _) => realSpots.isEmpty || s.x != realSpots.last.x,
            getDotPainter: (s, _, bar, _) => FlDotCirclePainter(
              radius: 3,
              color: Ox.graphite,
              strokeWidth: 1.5,
              strokeColor: _tone(projSpots.last.y),
            ),
          ),
        ),
    ];
    return Column(
      children: [
        SizedBox(
          height: 180,
          child: LineChart(
            LineChartData(
              minY: minY - pad,
              maxY: maxY + pad,
              gridData: _grid,
              borderData: FlBorderData(show: false),
              titlesData: _titles(
                left: (v) => moneyShort(v),
                bottom: (v, m) {
                  final i = v.toInt();
                  if (v != i.toDouble() || i < 0 || i >= months.length) return const SizedBox.shrink();
                  return Text(mesCorto(months[i].month), style: _axis);
                },
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [HorizontalLine(y: 0, color: Ox.darkGray, strokeWidth: 1.5)],
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => Ox.darkGray,
                  getTooltipItems: (touched) => [
                    for (final s in touched)
                      // El mes donde se unen las dos partes sale una sola vez.
                      s.barIndex == 1 && realSpots.isNotEmpty && s.x == realSpots.last.x
                          ? null
                          : LineTooltipItem(
                              '${months[s.x.toInt()].projected ? 'Proyectado' : 'Real'}\n${money0(s.y)}',
                              _tip,
                            ),
                  ],
                ),
              ),
              lineBarsData: bars,
            ),
          ),
        ),
        if (realSpots.isNotEmpty && projSpots.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              _Legend.line(_tone(realSpots.last.y), 'Real'),
              _Legend.dashed('Proyectado', color: _tone(projSpots.last.y)),
            ],
          ),
        ],
      ],
    );
  }
}

enum _Swatch { box, outlined, line, dashed }

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final _Swatch swatch;
  const _Legend(this.color, this.label) : swatch = _Swatch.box;
  const _Legend.outlined(this.label) : color = Ox.lightGray, swatch = _Swatch.outlined;
  const _Legend.line(this.color, this.label) : swatch = _Swatch.line;
  const _Legend.dashed(this.label, {this.color = Ox.lightGray}) : swatch = _Swatch.dashed;

  @override
  Widget build(BuildContext context) {
    final Widget mark = switch (swatch) {
      _Swatch.box => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      _Swatch.outlined => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.2),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      _Swatch.line => Container(width: 16, height: 2.5, color: color),
      _Swatch.dashed => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Container(width: 4, height: 1.5, color: color),
          ],
        ],
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [mark, const SizedBox(width: 5), Text(label, style: _axis)],
    );
  }
}
