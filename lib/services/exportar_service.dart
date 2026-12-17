import 'dart:io';
import 'package:excel/excel.dart' as xl;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../models/cierre_dia_model.dart';
import '../utils/formatters.dart';
import 'local_database.dart';
import 'supabase_service.dart';

enum FormatoExport { pdf, excel }

/// Qué se puede exportar
enum TipoReporte { inventario, ventas, fiados, gastos, cierres }

/// Período para ventas / gastos / cierres
enum PeriodoExport { hoy, semana, mes, todo }

extension PeriodoTexto on PeriodoExport {
  String get texto => switch (this) {
        PeriodoExport.hoy => 'Hoy',
        PeriodoExport.semana => 'Esta semana',
        PeriodoExport.mes => 'Este mes',
        PeriodoExport.todo => 'Todo',
      };
}

/// Tabla simple que sirve igual para PDF y Excel
class _Tabla {
  final String titulo;
  final List<String> columnas;
  final List<List<Object?>> filas;     // String o num
  final List<int> columnasDinero;      // índices que son montos
  final List<String> resumen;          // líneas de totales al final
  _Tabla(this.titulo, this.columnas, this.filas,
      {this.columnasDinero = const [], this.resumen = const []});
}

/// Exporta datos del negocio a PDF o Excel y abre el menú de compartir
/// (WhatsApp, correo, Drive…). Todo sale del teléfono: funciona sin internet.
class ExportarService {
  // ── Datos comunes ─────────────────────────────────────────
  static Future<String> _nombreNegocio() async {
    try {
      final eid = await SupabaseService.getEmpresaId();
      final db = await LocalDatabase.database;
      final r = await db.query('empresas', columns: ['nombre'],
          where: 'id = ?', whereArgs: [eid], limit: 1);
      if (r.isNotEmpty) return (r.first['nombre'] as String?) ?? 'Mi negocio';
    } catch (_) {}
    return 'Mi negocio';
  }

  static DateTime? _desde(PeriodoExport p) {
    final a = DateTime.now();
    final hoy = DateTime(a.year, a.month, a.day);
    return switch (p) {
      PeriodoExport.hoy => hoy,
      PeriodoExport.semana => hoy.subtract(Duration(days: a.weekday - 1)),
      PeriodoExport.mes => DateTime(a.year, a.month, 1),
      PeriodoExport.todo => null,
    };
  }

  static String _fecha(String? iso) {
    if (iso == null) return '';
    final d = DateTime.tryParse(iso.replaceAll('+00:00', 'Z'))?.toLocal();
    if (d == null) return iso;
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
  }

  static String _pago(String? t) => switch (t) {
        'fiado' => 'Fiado',
        'tarjeta' => 'Tarjeta',
        'transferencia' => 'Transferencia',
        _ => 'Efectivo',
      };

  // ── Construir cada reporte ────────────────────────────────
  static Future<_Tabla> _armar(TipoReporte tipo, PeriodoExport periodo) async {
    final eid = await SupabaseService.getEmpresaId() ?? '';
    final db = await LocalDatabase.database;
    final desde = _desde(periodo);
    final desdeIso = desde?.toUtc().toIso8601String() ?? '2000-01-01T00:00:00Z';

    switch (tipo) {
      case TipoReporte.inventario:
        final rows = await db.query('productos',
            where: 'empresa_id = ? AND activo = 1', whereArgs: [eid], orderBy: 'nombre ASC');
        double valorCosto = 0, valorVenta = 0;
        final filas = rows.map((p) {
          final stock = (p['stock_actual'] as num? ?? 0).toDouble();
          final min = (p['stock_minimo'] as num? ?? 0).toDouble();
          final costo = (p['precio_compra'] as num? ?? 0).toDouble();
          final precio = (p['precio_venta'] as num? ?? 0).toDouble();
          if (min >= 0) { valorCosto += stock * costo; valorVenta += stock * precio; }
          return <Object?>[
            p['nombre'], min < 0 ? '—' : stock, p['unidad'] ?? 'unidad', costo, precio,
            min < 0 ? 0 : stock * precio,
          ];
        }).toList();
        return _Tabla('Inventario',
            ['Producto', 'Cantidad', 'Unidad', 'Costo', 'Precio', 'Valor en venta'], filas,
            columnasDinero: [3, 4, 5],
            resumen: [
              'Productos: ${rows.length}',
              'Valor del inventario (costo): ${AppFormatters.moneda(valorCosto)}',
              'Valor del inventario (venta): ${AppFormatters.moneda(valorVenta)}',
            ]);

      case TipoReporte.ventas:
        final ventas = await db.rawQuery('''
          SELECT v.numero_venta, v.created_at, v.total, v.tipo_pago, c.nombre AS cliente,
                 (SELECT GROUP_CONCAT(CAST(d.cantidad AS INTEGER) || ' x ' || d.nombre_producto, ', ')
                    FROM detalle_ventas d WHERE d.venta_id = v.id) AS articulos
          FROM ventas v LEFT JOIN clientes c ON c.id = v.cliente_id
          WHERE v.empresa_id = ? AND v.estado = 'completada' AND v.created_at >= ?
          ORDER BY v.created_at DESC''', [eid, desdeIso]);
        double total = 0, contado = 0, fiado = 0;
        final filas = ventas.map((v) {
          final t = (v['total'] as num? ?? 0).toDouble();
          total += t;
          if (v['tipo_pago'] == 'fiado') { fiado += t; } else { contado += t; }
          return <Object?>[
            v['numero_venta'] != null ? '#${v['numero_venta']}' : '—',
            _fecha(v['created_at'] as String?), v['articulos'] ?? '',
            v['cliente'] ?? '', _pago(v['tipo_pago'] as String?), t,
          ];
        }).toList();
        return _Tabla('Ventas — ${periodo.texto}',
            ['N°', 'Fecha', 'Artículos', 'Cliente', 'Pago', 'Total'], filas,
            columnasDinero: [5],
            resumen: [
              'Ventas: ${ventas.length}',
              'De contado: ${AppFormatters.moneda(contado)}',
              'A fiado: ${AppFormatters.moneda(fiado)}',
              'TOTAL: ${AppFormatters.moneda(total)}',
            ]);

      case TipoReporte.fiados:
        final rows = await db.rawQuery('''
          SELECT COALESCE(c.nombre, f.cliente_nombre, 'Cliente') AS cliente, c.telefono,
                 f.monto_original, f.saldo_pendiente, f.created_at, f.fecha_limite
          FROM fiados f LEFT JOIN clientes c ON c.id = f.cliente_id
          WHERE f.empresa_id = ? AND f.estado = 'activo' AND f.saldo_pendiente > 0
          ORDER BY f.saldo_pendiente DESC''', [eid]);
        double debe = 0;
        final filas = rows.map((f) {
          final s = (f['saldo_pendiente'] as num? ?? 0).toDouble();
          debe += s;
          final lim = f['fecha_limite'] as String?;
          return <Object?>[
            f['cliente'], f['telefono'] ?? '', _fecha(f['created_at'] as String?).split(' ').first,
            lim != null ? _fecha(lim).split(' ').first : '',
            (f['monto_original'] as num? ?? 0).toDouble(), s,
          ];
        }).toList();
        return _Tabla('Cuentas por cobrar (fiados)',
            ['Cliente', 'Teléfono', 'Fecha', 'Límite', 'Original', 'Debe'], filas,
            columnasDinero: [4, 5],
            resumen: ['Fiados pendientes: ${rows.length}', 'TOTAL QUE TE DEBEN: ${AppFormatters.moneda(debe)}']);

      case TipoReporte.gastos:
        final rows = await db.query('gastos',
            where: 'empresa_id = ? AND created_at >= ?', whereArgs: [eid, desdeIso],
            orderBy: 'created_at DESC');
        double total = 0;
        final filas = rows.map((g) {
          final m = (g['monto'] as num? ?? 0).toDouble();
          total += m;
          return <Object?>[
            _fecha((g['fecha'] ?? g['created_at']) as String?).split(' ').first,
            g['descripcion'], g['categoria'], _pago(g['metodo_pago'] as String?), m,
          ];
        }).toList();
        return _Tabla('Gastos — ${periodo.texto}',
            ['Fecha', 'Descripción', 'Categoría', 'Pago', 'Monto'], filas,
            columnasDinero: [4],
            resumen: ['Gastos: ${rows.length}', 'TOTAL: ${AppFormatters.moneda(total)}']);

      case TipoReporte.cierres:
        final rows = await db.query('cierres_dia',
            where: 'empresa_id = ? AND created_at >= ?', whereArgs: [eid, desdeIso],
            orderBy: 'created_at DESC');
        final filas = rows.map((c) => <Object?>[
              _fecha(c['created_at'] as String?),
              (c['total_ventas'] as num? ?? 0).toDouble(),
              (c['total_gastos'] as num? ?? 0).toDouble(),
              (c['efectivo_esperado'] as num? ?? 0).toDouble(),
              (c['efectivo_contado'] as num? ?? 0).toDouble(),
              (c['diferencia'] as num? ?? 0).toDouble(),
            ]).toList();
        return _Tabla('Cierres de caja — ${periodo.texto}',
            ['Fecha', 'Ventas', 'Gastos', 'Esperado', 'Contado', 'Diferencia'], filas,
            columnasDinero: [1, 2, 3, 4, 5], resumen: ['Cierres: ${rows.length}']);
    }
  }

  // ── Generar archivos ──────────────────────────────────────
  static final _verde = PdfColor.fromHex('#0B7A55');

  /// La letra básica del PDF no trae algunos símbolos: cambiarlos por simples
  static String _s(String x) => x
      .replaceAll('—', '-').replaceAll('–', '-').replaceAll('…', '...')
      .replaceAll('✓', '').replaceAll('✅', '').replaceAll('“', '"').replaceAll('”', '"');

  static Future<List<int>> _pdf(_Tabla t, String negocio) async {
    final doc = pw.Document();
    String celda(Object? v, int i) => _s(
        v is num && t.columnasDinero.contains(i) ? AppFormatters.moneda(v.toDouble())
        : v is num ? (v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2))
        : (v?.toString() ?? ''));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      header: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(_s(negocio), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _verde)),
          pw.Text(_fecha(DateTime.now().toIso8601String()),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        ]),
        pw.SizedBox(height: 2),
        pw.Text(_s(t.titulo), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Divider(color: _verde, thickness: 1.2),
      ]),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('NegocioPro · Página ${ctx.pageNumber} de ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      ),
      build: (ctx) => [
        if (t.filas.isEmpty)
          pw.Padding(padding: const pw.EdgeInsets.all(20),
              child: pw.Text('Sin datos en este período.'))
        else
          pw.TableHelper.fromTextArray(
            headers: t.columnas.map(_s).toList(),
            data: [for (final f in t.filas) [for (var i = 0; i < f.length; i++) celda(f[i], i)]],
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: pw.BoxDecoration(color: _verde),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F6F3)),
            cellAlignments: {for (final i in t.columnasDinero) i: pw.Alignment.centerRight},
            border: null,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          ),
        if (t.resumen.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFE7F5EF),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              for (final r in t.resumen)
                pw.Text(_s(r), style: pw.TextStyle(fontSize: 10,
                    fontWeight: r.startsWith('TOTAL') ? pw.FontWeight.bold : pw.FontWeight.normal)),
            ]),
          ),
        ],
      ],
    ));
    return doc.save();
  }

  static List<int> _excel(_Tabla t, String negocio) {
    final libro = xl.Excel.createExcel();
    final nombreHoja = t.titulo.split(' — ').first;
    final porDefecto = libro.getDefaultSheet();
    final hoja = libro[nombreHoja];
    if (porDefecto != null && porDefecto != nombreHoja) libro.delete(porDefecto);

    final estiloTitulo = xl.CellStyle(bold: true, fontSize: 14,
        fontColorHex: xl.ExcelColor.fromHexString('#0B7A55'));
    final estiloEncabezado = xl.CellStyle(bold: true,
        backgroundColorHex: xl.ExcelColor.fromHexString('#0B7A55'),
        fontColorHex: xl.ExcelColor.white);

    hoja.appendRow([xl.TextCellValue('$negocio — ${t.titulo}')]);
    hoja.row(0).first?.cellStyle = estiloTitulo;
    hoja.appendRow([xl.TextCellValue('Generado: ${_fecha(DateTime.now().toIso8601String())}')]);
    hoja.appendRow([]);
    hoja.appendRow([for (final c in t.columnas) xl.TextCellValue(c)]);
    for (final c in hoja.row(3)) { c?.cellStyle = estiloEncabezado; }
    for (final f in t.filas) {
      hoja.appendRow([
        for (final v in f)
          v is num ? xl.DoubleCellValue(v.toDouble()) : xl.TextCellValue(v?.toString() ?? '')
      ]);
    }
    hoja.appendRow([]);
    for (final r in t.resumen) { hoja.appendRow([xl.TextCellValue(r)]); }
    for (var i = 0; i < t.columnas.length; i++) {
      hoja.setColumnWidth(i, i == 0 || t.columnas[i] == 'Artículos' ? 32 : 16);
    }
    return libro.encode() ?? <int>[];
  }

  /// Genera el reporte y abre "Compartir"
  static Future<void> exportar(TipoReporte tipo, FormatoExport formato,
      {PeriodoExport periodo = PeriodoExport.mes}) async {
    final t = await _armar(tipo, periodo);
    final negocio = await _nombreNegocio();
    final bytes = formato == FormatoExport.pdf ? await _pdf(t, negocio) : _excel(t, negocio);
    final ext = formato == FormatoExport.pdf ? 'pdf' : 'xlsx';
    final hoy = DateTime.now();
    final nombre = '${t.titulo.split(' — ').first.replaceAll(' ', '_')}_'
        '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}.$ext';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$nombre');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)], subject: '$negocio — ${t.titulo}');
  }

  /// PDF de UN cierre de caja, para compartirlo por WhatsApp
  static Future<void> compartirCierre(CierreDiaModel c) async {
    final negocio = await _nombreNegocio();
    final filas = <List<Object?>>[
      ['Ventas totales', c.totalVentas],
      ['Cantidad de ventas', c.cantidadVentas],
      ['Gastos', c.totalGastos],
      ['Ganancia real', c.gananciaReal],
      ['Efectivo esperado', c.efectivoEsperado],
      ['Efectivo contado', c.efectivoContado],
      ['Diferencia', c.diferencia],
    ];
    final t = _Tabla('Cierre de caja — ${_fecha(c.fecha.toIso8601String())}',
        ['Concepto', 'Monto'],
        filas.map((f) => f[0] == 'Cantidad de ventas'
            ? <Object?>[f[0], (f[1] as int).toString()] : f).toList(),
        columnasDinero: [1],
        resumen: [
          c.diferencia == 0 ? 'Caja cuadrada'
              : c.diferencia > 0 ? 'Sobran ${AppFormatters.moneda(c.diferencia)}'
              : 'Faltan ${AppFormatters.moneda(-c.diferencia)}',
          if ((c.notas ?? '').isNotEmpty) 'Notas: ${c.notas}',
        ]);
    final bytes = await _pdf(t, negocio);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Cierre_${c.fecha.year}-${c.fecha.month}-${c.fecha.day}.pdf');
    await f.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(f.path)], subject: '$negocio — Cierre de caja');
  }
}
