import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_palette.dart';
import '../../services/guia_service.dart';
import '../../services/inventario_service.dart';
import '../dashboard/dashboard_screen.dart';
import '../ventas/pos_screen.dart';
import 'catalogo_rapido_screen.dart';
import 'primer_paso_screen.dart';

/// Primera pantalla después de crear la cuenta: un solo toque.
/// Elige su tipo de negocio, se le cargan los productos comunes
/// (sin precio, el precio se pone al venderlos la primera vez)
/// y entra directo a Vender.
class TipoNegocioScreen extends StatefulWidget {
  final String nombreNegocio;
  const TipoNegocioScreen({super.key, this.nombreNegocio = ''});

  @override
  State<TipoNegocioScreen> createState() => _TipoNegocioScreenState();
}

class _TipoNegocioScreenState extends State<TipoNegocioScreen> {
  String? _cargando; // tipo que se está cargando

  Future<void> _elegir(String? tipo) async {
    if (_cargando != null) return;
    setState(() => _cargando = tipo ?? 'otro');
    try {
      final prefs = await SharedPreferences.getInstance();
      if (tipo != null) {
        await prefs.setString('tipo_negocio', tipo);
        final lista = CatalogoRapidoScreen.listasNegocio[tipo];
        if (lista != null) {
          await InventarioService.cargarCatalogoInicial(
              lista.values.expand((l) => l).toList());
        }
      }
      // Ya no mostrar las pantallas viejas de bienvenida
      await GuiaService.marcarBienvenida();
      await PrimerPasoScreen.marcarVista();
      await GuiaService.marcarModulo('pos');
    } catch (_) {}
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DashboardScreen()),
      (route) => false,
    );
    nav.push(MaterialPageRoute(builder: (_) => const PosScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final tipos = CatalogoRapidoScreen.tiposNegocio.entries.toList();
    final nombre = widget.nombreNegocio.trim();

    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nombre.isEmpty ? '👋 ¡Bienvenido!' : '👋 ¡Bienvenido, $nombre!',
                style: GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.w700,
                    color: pal.textPrimary)),
            const SizedBox(height: 6),
            Text('¿Qué tipo de negocio tienes?',
                style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w600,
                    color: pal.textPrimary)),
            const SizedBox(height: 4),
            Text('Te dejamos tus productos listos para vender. '
                'El precio lo pones la primera vez que vendas cada uno.',
                style: GoogleFonts.poppins(fontSize: 13, color: pal.textMuted, height: 1.35)),
            const SizedBox(height: 18),
            Expanded(
              child: GridView.builder(
                itemCount: tipos.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12,
                  childAspectRatio: 1.45,
                ),
                itemBuilder: (_, i) {
                  final t = tipos[i];
                  // 'Colmado' → emoji y texto por separado
                  final partes = t.value.split(' ');
                  final emoji = partes.first;
                  final texto = partes.skip(1).join(' ');
                  final cargando = _cargando == t.key;
                  return Material(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _elegir(t.key),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: cargando ? pal.primary : pal.cardBorder,
                              width: cargando ? 2 : 1),
                        ),
                        padding: const EdgeInsets.all(10),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          cargando
                              ? SizedBox(width: 30, height: 30,
                                  child: CircularProgressIndicator(strokeWidth: 3, color: pal.primary))
                              : Text(emoji, style: const TextStyle(fontSize: 30)),
                          const SizedBox(height: 8),
                          Text(texto, textAlign: TextAlign.center, maxLines: 2,
                              style: GoogleFonts.poppins(fontSize: 13.5,
                                  fontWeight: FontWeight.w600, color: pal.textPrimary)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: _cargando != null ? null : () => _elegir(null),
                child: Text(_cargando == 'otro' ? 'Entrando…' : 'Otro tipo de negocio · Empezar sin lista',
                    style: GoogleFonts.poppins(fontSize: 13.5, color: pal.textMuted,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
