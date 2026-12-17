import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_palette.dart';
import '../../models/producto_model.dart';
import '../../services/inventario_service.dart';

/// Carga rápida: el usuario marca los productos típicos de colmado que vende,
/// pone precio y cantidad, y se guardan todos de una vez.
class CatalogoRapidoScreen extends StatefulWidget {
  const CatalogoRapidoScreen({super.key});

  // ── Tipos de negocio y su lista de productos comunes ─────────────
  static const tiposNegocio = <String, String>{
    'colmado': '🏪 Colmado',
    'tienda': '🛍️ Tienda / Variedades',
    'perfumeria': '💐 Perfumería',
    'cafeteria': '☕ Cafetería',
    'ropa': '👕 Ropa y calzado',
    'belleza': '💅 Belleza',
    'ferreteria': '🔧 Ferretería',
    'electro': '📱 Celulares y electrónica',
  };

  /// Lista por tipo: categoría → [nombre, unidad]
  static const Map<String, Map<String, List<List<String>>>> listasNegocio = {
    'colmado': {
      '🍺 Bebidas': [['Cerveza Presidente','unidad'],['Cerveza Presidente Light','unidad'],['Refresco Coca-Cola','unidad'],['Refresco Pepsi','unidad'],['Refresco Country Club','unidad'],['Malta Morena','unidad'],['Agua Planeta Azul','unidad'],['Jugo Rica','unidad'],['Ron Brugal','botella'],['Ron Barceló','botella']],
      '🍚 Despensa': [['Arroz','libra'],['Habichuelas','libra'],['Azúcar','libra'],['Sal','paquete'],['Aceite','botella'],['Espaguetis','paquete'],['Sopita (cubito)','unidad'],['Sazón','paquete'],['Salsa de tomate','unidad'],['Café','paquete'],['Avena','paquete'],['Harina','libra'],['Sardinas','unidad'],['Arenque','unidad']],
      '🥚 Frescos': [['Huevos','unidad'],['Salami','libra'],['Queso de freír','libra'],['Pan de agua','unidad'],['Leche','litro'],['Plátanos','unidad'],['Cebolla','libra'],['Ajo','unidad']],
      '🧼 Limpieza': [['Jabón de cuaba','unidad'],['Detergente','paquete'],['Cloro','galón'],['Papel de baño','unidad'],['Jabón de baño','unidad'],['Pasta de dientes','unidad']],
      '🍬 Picaderas': [['Galletas','unidad'],['Papitas','unidad'],['Chicles','unidad'],['Caramelos','unidad'],['Platanitos','unidad']],
      '🔌 Otros': [['Tarjeta de recarga','unidad'],['Fósforos','unidad'],['Velas','unidad'],['Funda plástica','unidad'],['Hielo','funda']],
    },
    'tienda': {
      '🏠 Hogar': [['Vasos','unidad'],['Platos','unidad'],['Toallas','unidad'],['Sábanas','unidad'],['Cortinas','unidad'],['Organizadores','unidad']],
      '🎒 Escolar y oficina': [['Cuadernos','unidad'],['Lapiceros','unidad'],['Mochilas','unidad'],['Lápices de colores','paquete'],['Folders','unidad']],
      '🧸 Juguetes y regalos': [['Peluches','unidad'],['Muñecas','unidad'],['Carritos','unidad'],['Bolsas de regalo','unidad'],['Globos','paquete']],
      '🔌 Accesorios': [['Cargadores','unidad'],['Audífonos','unidad'],['Baterías','paquete'],['Bombillos','unidad'],['Extensiones','unidad']],
      '🧼 Cuidado personal': [['Desodorante','unidad'],['Shampoo','unidad'],['Crema corporal','unidad'],['Cepillo de dientes','unidad']],
    },
    'perfumeria': {
      '🌸 Perfumes dama': [['Perfume dama 100ml','unidad'],['Perfume dama 50ml','unidad'],['Body splash','unidad'],['Colonia dama','unidad']],
      '🌿 Perfumes caballero': [['Perfume caballero 100ml','unidad'],['Perfume caballero 50ml','unidad'],['Colonia caballero','unidad'],['After shave','unidad']],
      '🧴 Cuidado de la piel': [['Crema hidratante','unidad'],['Loción corporal','unidad'],['Protector solar','unidad'],['Exfoliante','unidad']],
      '🎁 Sets y regalos': [['Set de regalo','unidad'],['Estuche','unidad'],['Decants / muestras','unidad']],
    },
    'cafeteria': {
      '☕ Bebidas calientes': [['Café negro','unidad'],['Café con leche','unidad'],['Capuchino','unidad'],['Chocolate caliente','unidad'],['Té','unidad']],
      '🥤 Bebidas frías': [['Jugo natural','unidad'],['Batida','unidad'],['Frappé','unidad'],['Refresco','unidad'],['Agua','unidad']],
      '🥪 Comida': [['Sándwich','unidad'],['Empanada','unidad'],['Pastelito','unidad'],['Quipe','unidad'],['Croissant','unidad'],['Desayuno completo','unidad']],
      '🍰 Postres': [['Bizcocho (porción)','unidad'],['Galletas','unidad'],['Flan','unidad'],['Muffin','unidad']],
    },
    'ropa': {
      '👚 Dama': [['Blusa','unidad'],['Pantalón dama','unidad'],['Vestido','unidad'],['Falda','unidad'],['Ropa interior dama','unidad']],
      '👔 Caballero': [['Camisa','unidad'],['Polo','unidad'],['Pantalón caballero','unidad'],['Bermuda','unidad'],['Ropa interior caballero','unidad']],
      '🧒 Niños': [['Conjunto niño','unidad'],['Conjunto niña','unidad'],['Pijama','unidad']],
      '👟 Calzado': [['Tenis','par'],['Sandalias','par'],['Zapatos de vestir','par'],['Chancletas','par']],
      '👜 Accesorios': [['Cartera','unidad'],['Correa','unidad'],['Gorra','unidad'],['Medias','par']],
    },
    'belleza': {
      '💇 Servicios': [['Lavado y secado','unidad'],['Corte de pelo','unidad'],['Tinte','unidad'],['Manicure','unidad'],['Pedicure','unidad'],['Cejas','unidad']],
      '🧴 Productos': [['Shampoo profesional','unidad'],['Acondicionador','unidad'],['Mascarilla capilar','unidad'],['Tinte (caja)','unidad'],['Esmalte de uñas','unidad']],
      '💄 Maquillaje': [['Base','unidad'],['Labial','unidad'],['Pestañina','unidad'],['Polvo compacto','unidad']],
    },
    'ferreteria': {
      '🔨 Herramientas': [['Martillo','unidad'],['Destornillador','unidad'],['Alicate','unidad'],['Cinta métrica','unidad'],['Segueta','unidad']],
      '🔩 Tornillería': [['Clavos','libra'],['Tornillos','paquete'],['Tarugos','paquete'],['Tuercas','paquete']],
      '💡 Eléctrico': [['Cable eléctrico','pie'],['Bombillo LED','unidad'],['Toma corriente','unidad'],['Interruptor','unidad'],['Cinta aislante','unidad']],
      '🚰 Plomería': [['Tubo PVC','unidad'],['Codo PVC','unidad'],['Llave de paso','unidad'],['Pegamento PVC','unidad']],
      '🎨 Pintura': [['Pintura (galón)','galón'],['Brocha','unidad'],['Rolo','unidad'],['Thinner','galón']],
    },
    'electro': {
      '📱 Celulares': [['Celular','unidad'],['Forro / funda','unidad'],['Protector de pantalla','unidad'],['Cargador','unidad'],['Cable USB','unidad']],
      '🎧 Audio': [['Audífonos','unidad'],['Bocina bluetooth','unidad'],['Audífonos inalámbricos','unidad']],
      '🔧 Servicios': [['Cambio de pantalla','unidad'],['Cambio de batería','unidad'],['Reparación','unidad'],['Desbloqueo','unidad']],
      '💾 Accesorios': [['Memoria USB','unidad'],['Tarjeta SD','unidad'],['Power bank','unidad'],['Reloj inteligente','unidad']],
    },
  };

  @override
  State<CatalogoRapidoScreen> createState() => _CatalogoRapidoScreenState();
}

class _ItemCatalogo {
  final String nombre;
  final String unidad;
  bool marcado = false;
  final precioCtrl = TextEditingController();
  final cantCtrl = TextEditingController();
  _ItemCatalogo(this.nombre, [this.unidad = 'unidad']);

  double get precio => double.tryParse(precioCtrl.text.replaceAll(',', '.')) ?? 0;
  double get cantidad => double.tryParse(cantCtrl.text.replaceAll(',', '.')) ?? 0;
  void dispose() { precioCtrl.dispose(); cantCtrl.dispose(); }
}

class _CatalogoRapidoScreenState extends State<CatalogoRapidoScreen> {

  String _tipo = 'colmado';
  late Map<String, List<_ItemCatalogo>> _catalogo = _armarCatalogo('colmado');

  Map<String, List<_ItemCatalogo>> _armarCatalogo(String tipo) => {
    for (final e in (CatalogoRapidoScreen.listasNegocio[tipo] ?? CatalogoRapidoScreen.listasNegocio['colmado']!).entries)
      e.key: [for (final i in e.value) _ItemCatalogo(i[0], i[1])],
  };

  @override
  void initState() {
    super.initState();
    _cargarTipo();
  }

  Future<void> _cargarTipo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getString('tipo_negocio');
      if (t != null && CatalogoRapidoScreen.listasNegocio.containsKey(t) && mounted) {
        setState(() { _tipo = t; _catalogo = _armarCatalogo(t); });
      }
    } catch (_) {}
  }

  Future<void> _cambiarTipo(String t) async {
    if (t == _tipo) return;
    // Si ya marcó productos, avisar que se pierden al cambiar de lista
    if (_marcados.isNotEmpty) {
      final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('¿Cambiar de lista?'),
        content: const Text('Los productos que marcaste en esta lista se desmarcan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sí, cambiar')),
        ],
      ));
      if (ok != true) return;
    }
    final viejos = _todos;
    setState(() { _tipo = t; _catalogo = _armarCatalogo(t); });
    // Liberar los campos viejos después de que la pantalla se redibuje
    Future.delayed(const Duration(milliseconds: 500), () {
      for (final i in viejos) { i.dispose(); }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tipo_negocio', t);
    } catch (_) {}
  }

  bool _guardando = false;
  final _buscarCtrl = TextEditingController();

  List<_ItemCatalogo> get _todos => _catalogo.values.expand((l) => l).toList();
  List<_ItemCatalogo> get _marcados => _todos.where((i) => i.marcado).toList();

  @override
  void dispose() {
    for (final i in _todos) { i.dispose(); }
    _buscarCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final marcados = _marcados;
    if (marcados.isEmpty) return;
    final sinPrecio = marcados.where((i) => i.precio <= 0).toList();
    if (sinPrecio.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Ponle precio a: ${sinPrecio.map((i) => i.nombre).take(3).join(', ')}'
            '${sinPrecio.length > 3 ? '…' : ''}'),
        backgroundColor: Colors.orange.shade700,
      ));
      return;
    }
    final sinCantidad = marcados.where((i) => i.cantidad <= 0).toList();
    if (sinCantidad.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Pon cuántos tienes de: ${sinCantidad.map((i) => i.nombre).take(3).join(', ')}'
            '${sinCantidad.length > 3 ? '…' : ''}'),
        backgroundColor: Colors.orange.shade700,
      ));
      return;
    }
    setState(() => _guardando = true);
    int ok = 0;
    for (final i in marcados) {
      final guardado = await InventarioService.guardarProducto(ProductoModel(
        id: '',
        empresaId: '',
        nombre: i.nombre,
        precioVenta: i.precio,
        stockActual: i.cantidad,
        unidad: i.unidad,
      ));
      if (guardado) ok++;
    }
    if (!mounted) return;
    setState(() => _guardando = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('¡Listo! $ok producto${ok == 1 ? '' : 's'} agregado${ok == 1 ? '' : 's'} a tu inventario 🎉'),
      backgroundColor: Colors.green.shade700,
    ));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final q = _buscarCtrl.text.toLowerCase().trim();
    final n = _marcados.length;

    return Scaffold(
      backgroundColor: pal.background,
      appBar: AppBar(
        title: Text('Carga rápida', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
      ),
      body: Column(children: [
        // ¿Qué tipo de negocio tienes?
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('¿Qué tipo de negocio tienes?',
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600,
                    color: pal.textPrimary)),
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            children: [
              for (final t in CatalogoRapidoScreen.tiposNegocio.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(t.value, style: GoogleFonts.poppins(fontSize: 12.5,
                        fontWeight: _tipo == t.key ? FontWeight.w600 : FontWeight.w500,
                        color: _tipo == t.key ? Colors.white : pal.textSecondary)),
                    selected: _tipo == t.key,
                    selectedColor: pal.primary,
                    backgroundColor: pal.surface,
                    showCheckmark: false,
                    side: BorderSide(color: _tipo == t.key ? pal.primary : pal.cardBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    onSelected: (_) => _cambiarTipo(t.key),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Marca los productos que vendes y ponles precio. '
              'Después puedes agregar más, con foto, desde Inventario.',
              style: GoogleFonts.poppins(fontSize: 12.5, color: pal.textSecondary, height: 1.4)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _buscarCtrl,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.poppins(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Buscar producto…',
              prefixIcon: Icon(Icons.search_rounded, color: pal.textMuted),
              filled: true, fillColor: pal.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.cardBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.cardBorder)),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            children: [
              for (final entry in _catalogo.entries) ...(() {
                final items = entry.value.where((i) => q.isEmpty || i.nombre.toLowerCase().contains(q)).toList();
                if (items.isEmpty) return <Widget>[];
                return <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 8),
                    child: Text(entry.key,
                        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                  ),
                  ...items.map((i) => _fila(pal, i)),
                ];
              })(),
            ],
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: (n == 0 || _guardando) ? null : _guardar,
              style: ElevatedButton.styleFrom(
                backgroundColor: pal.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: _guardando
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(n == 0 ? 'Marca los productos que vendes' : 'Agregar $n producto${n == 1 ? '' : 's'}',
                      style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fila(AppPalette pal, _ItemCatalogo i) {
    final fmt = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))];
    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          labelStyle: GoogleFonts.poppins(fontSize: 11, color: pal.textMuted),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          filled: true, fillColor: pal.background,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: pal.cardBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: pal.cardBorder)),
        );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: i.marcado ? pal.primary.withValues(alpha: 0.5) : pal.cardBorder),
      ),
      child: Column(children: [
        InkWell(
          onTap: () => setState(() => i.marcado = !i.marcado),
          borderRadius: BorderRadius.circular(12),
          child: Row(children: [
            Checkbox(
              value: i.marcado,
              activeColor: pal.primary,
              onChanged: (v) => setState(() => i.marcado = v ?? false),
            ),
            Expanded(child: Text(i.nombre,
                style: GoogleFonts.poppins(fontSize: 14,
                    fontWeight: i.marcado ? FontWeight.w600 : FontWeight.w500,
                    color: pal.textPrimary))),
            Text(i.unidad, style: GoogleFonts.poppins(fontSize: 11, color: pal.textMuted)),
          ]),
        ),
        if (i.marcado)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
            child: Row(children: [
              Expanded(child: TextField(
                controller: i.precioCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: fmt,
                style: GoogleFonts.poppins(fontSize: 14),
                decoration: deco('Precio RD\$'),
              )),
              const SizedBox(width: 10),
              Expanded(child: TextField(
                controller: i.cantCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: fmt,
                style: GoogleFonts.poppins(fontSize: 14),
                decoration: deco('¿Cuántos tienes?'),
              )),
            ]),
          ),
      ]),
    );
  }
}
