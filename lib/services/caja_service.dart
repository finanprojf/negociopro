import 'package:shared_preferences/shared_preferences.dart';
import 'local_database.dart';
import 'supabase_service.dart';

/// Apertura de caja: con cuánto efectivo empieza el negocio.
/// Se abre al vender por primera vez después de un cuadre, y se cierra
/// sola al guardar el Cuadre de Caja.
class CajaService {
  static const _kAbierta = 'caja_abierta';
  static const _kFondo   = 'caja_fondo_inicial';
  static const _kDesde   = 'caja_abierta_desde';

  static Future<({bool abierta, double fondo, DateTime? desde})> estado() async {
    final p = await SharedPreferences.getInstance();
    final desde = p.getString(_kDesde);
    return (
      abierta: p.getBool(_kAbierta) ?? false,
      fondo: p.getDouble(_kFondo) ?? 0,
      desde: desde != null ? DateTime.tryParse(desde)?.toLocal() : null,
    );
  }

  static Future<void> abrir(double fondo) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAbierta, true);
    await p.setDouble(_kFondo, fondo < 0 ? 0 : fondo);
    await p.setString(_kDesde, DateTime.now().toUtc().toIso8601String());
  }

  /// Se llama al guardar el cuadre: la próxima venta pedirá abrir otra vez
  static Future<void> cerrar() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAbierta, false);
    await p.remove(_kFondo);
    await p.remove(_kDesde);
  }

  /// Fondo inicial de la caja abierta (0 si no hay caja abierta)
  static Future<double> fondoActual() async {
    final e = await estado();
    return e.abierta ? e.fondo : 0;
  }

  /// Sugerencia: lo que se contó en el último cuadre
  static Future<double?> ultimoEfectivoContado() async {
    try {
      final eid = await SupabaseService.getEmpresaId();
      if (eid == null) return null;
      final db = await LocalDatabase.database;
      final r = await db.query('cierres_dia', columns: ['efectivo_contado'],
          where: 'empresa_id = ?', whereArgs: [eid],
          orderBy: 'created_at DESC', limit: 1);
      if (r.isEmpty) return null;
      return (r.first['efectivo_contado'] as num?)?.toDouble();
    } catch (_) {
      return null;
    }
  }
}
