import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/exportar_service.dart';
import '../theme/app_palette.dart';

/// Hoja "Exportar datos": el usuario elige qué y en qué formato (PDF o Excel)
class ExportarSheet extends StatefulWidget {
  const ExportarSheet({super.key});

  static Future<void> mostrar(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        useSafeArea: true,
        builder: (_) => const ExportarSheet(),
      );

  @override
  State<ExportarSheet> createState() => _ExportarSheetState();
}

class _ExportarSheetState extends State<ExportarSheet> {
  PeriodoExport _periodo = PeriodoExport.mes;
  String? _generando; // "tipo-formato" mientras se crea el archivo

  static const _opciones = <({TipoReporte tipo, IconData icono, String titulo, String sub, bool conPeriodo})>[
    (tipo: TipoReporte.ventas, icono: Icons.point_of_sale_rounded, titulo: 'Ventas',
        sub: 'Cada venta con artículos y forma de pago', conPeriodo: true),
    (tipo: TipoReporte.inventario, icono: Icons.inventory_2_rounded, titulo: 'Inventario',
        sub: 'Productos, cantidades y valor', conPeriodo: false),
    (tipo: TipoReporte.fiados, icono: Icons.account_balance_wallet_rounded, titulo: 'Te deben',
        sub: 'Fiados pendientes por cliente', conPeriodo: false),
    (tipo: TipoReporte.gastos, icono: Icons.receipt_long_rounded, titulo: 'Gastos',
        sub: 'Salidas de dinero', conPeriodo: true),
    (tipo: TipoReporte.cierres, icono: Icons.lock_clock_rounded, titulo: 'Cierres de caja',
        sub: 'Esperado, contado y diferencia', conPeriodo: true),
  ];

  Future<void> _exportar(TipoReporte t, FormatoExport f) async {
    setState(() => _generando = '${t.name}-${f.name}');
    try {
      await ExportarService.exportar(t, f, periodo: _periodo);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('No se pudo crear el archivo: $e'),
          backgroundColor: AppPalette.of(context).danger,
        ));
      }
    }
    if (mounted) setState(() => _generando = null);
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);

    Widget boton(TipoReporte t, FormatoExport f) {
      final esPdf = f == FormatoExport.pdf;
      final color = esPdf ? const Color(0xFFE5484D) : const Color(0xFF1D8F5A);
      final cargando = _generando == '${t.name}-${f.name}';
      return Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _generando != null ? null : () => _exportar(t, f),
          child: SizedBox(
            width: 62, height: 34,
            child: Center(
              child: cargando
                  ? SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: color))
                  : Text(esPdf ? 'PDF' : 'Excel', style: GoogleFonts.poppins(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: pal.cardBorder, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Text('Exportar datos', style: GoogleFonts.poppins(
              fontSize: 19, fontWeight: FontWeight.w700, color: pal.textPrimary)),
          Text('Crea un PDF o Excel y compártelo por WhatsApp, correo o Drive.',
              style: GoogleFonts.poppins(fontSize: 12.5, color: pal.textMuted)),
          const SizedBox(height: 14),
          // Período
          Wrap(spacing: 8, children: [
            for (final p in PeriodoExport.values)
              ChoiceChip(
                label: Text(p.texto, style: GoogleFonts.poppins(fontSize: 12,
                    fontWeight: _periodo == p ? FontWeight.w600 : FontWeight.w500,
                    color: _periodo == p ? Colors.white : pal.textSecondary)),
                selected: _periodo == p,
                selectedColor: pal.primary,
                backgroundColor: pal.surfaceAlt,
                showCheckmark: false,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                onSelected: (_) => setState(() => _periodo = p),
              ),
          ]),
          const SizedBox(height: 12),
          for (final o in _opciones) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              decoration: BoxDecoration(
                color: pal.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: pal.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(o.icono, color: pal.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.titulo, style: GoogleFonts.poppins(fontSize: 14,
                      fontWeight: FontWeight.w600, color: pal.textPrimary)),
                  Text(o.conPeriodo ? '${o.sub} · ${_periodo.texto}' : o.sub,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 11, color: pal.textMuted)),
                ])),
                const SizedBox(width: 6),
                boton(o.tipo, FormatoExport.pdf),
                const SizedBox(width: 6),
                boton(o.tipo, FormatoExport.excel),
              ]),
            ),
            const SizedBox(height: 8),
          ],
        ]),
      ),
    );
  }
}
