import 'package:flutter/material.dart';
import '../../widgets/campo_articulo.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../seguridad/pin_entrada_dialog.dart';
import '../inventario/scanner_screen.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';
import '../../models/producto_model.dart';
import '../../utils/formatters.dart';
import '../../services/inventario_service.dart';
import '../../services/venta_service.dart';
import '../../services/caja_service.dart';
import '../../services/supabase_service.dart';
import '../../services/printer_service.dart';
import '../../services/cliente_service.dart';
import '../../models/cliente_model.dart';
import 'historial_ventas_screen.dart';
import '../../utils/responsive.dart';
import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../widgets/guia_modulo_banner.dart';
class _ItemCarrito {
  final ProductoModel producto;
  double cantidad;

  _ItemCarrito({required this.producto, this.cantidad = 1});

  double get subtotal => producto.precioEfectivo * cantidad;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchCtrl = TextEditingController();
  List<ProductoModel> _productos = [];
  List<ProductoModel> _filtrados = [];
  final List<_ItemCarrito> _carrito = [];
  // Map rápido para lookup O(1) en lugar de O(n) con .where()
  final Map<String, int> _carritoMap = {}; // productoId -> índice en _carrito
  Timer? _debounceSearch;
  bool _loading = true;
  String _tipoPago = 'efectivo';
  bool _procesandoVenta = false; // guard anti double-tap
String? _clienteSeleccionado;
List<Map<String, String>> _clientesFiltrados = [];
List<Map<String, String>> _clientesDemo = [];
  double get _total => _carrito.fold(0, (s, i) => s + i.subtotal);
  int get _totalItems => _carrito.fold(0, (s, i) => s + i.cantidad.toInt());
double _montoIngresadoTemp = 0;

  @override
 void initState() {
    super.initState();
    _cargarProductos();
    _clientesFiltrados = _clientesDemo;
    _cargarClientes();
    // Abrir caja es OPCIONAL: no se pide sola, se toca el botón de arriba
    _verificarCaja();
  }

  bool _cajaAbierta = false;

  Future<void> _verificarCaja() async {
    final e = await CajaService.estado();
    if (mounted) setState(() => _cajaAbierta = e.abierta);
  }

  void _reemplazarProducto(ProductoModel p) {
    if (!mounted) return;
    setState(() {
      _productos = [for (final x in _productos) x.id == p.id ? p : x];
      final q = _searchCtrl.text.trim().toLowerCase();
      _filtrados = q.isEmpty
          ? List.from(_productos)
          : _productos.where((x) => x.nombre.toLowerCase().contains(q)).toList();
    });
  }

  /// Producto de la lista sin precio: se pregunta una sola vez y se guarda.
  Future<void> _ponerPrecioYAgregar(ProductoModel p) async {
    final ctrl = TextEditingController();
    final precio = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('¿A cuánto vendes ${p.nombre}?',
            style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w700)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: ctrl,
            autofocus: true,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
            style: GoogleFonts.poppins(fontSize: 26, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(prefixText: 'RD\$ ', hintText: '0'),
            onSubmitted: (v) => Navigator.pop(d,
                double.tryParse(v.replaceAll(',', '.'))),
          ),
          const SizedBox(height: 8),
          Text('Se guarda y no te lo vuelvo a preguntar.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(d,
                double.tryParse(ctrl.text.replaceAll(',', '.'))),
            child: const Text('Guardar y vender'),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), ctrl.dispose);
    if (precio == null || precio <= 0 || !mounted) return;
    await InventarioService.actualizarPrecio(p, precio);
    final nuevo = p.copyWith(precioVenta: precio);
    _reemplazarProducto(nuevo);
    _agregar(nuevo);
  }

  Future<void> _mostrarAbrirCaja() async {
    final sugerido = await CajaService.ultimoEfectivoContado();
    final ctrl = TextEditingController(
        text: sugerido != null && sugerido > 0 ? sugerido.toStringAsFixed(0) : '');
    if (!mounted) return;
    final abrir = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sCtx) => StatefulBuilder(builder: (sCtx, setS) => Container(
        padding: EdgeInsets.fromLTRB(22, 18, 22,
            22 + MediaQuery.of(sCtx).viewInsets.bottom + MediaQuery.of(sCtx).padding.bottom),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [AppColors.primaryDark, AppColors.primaryLight]),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: const Icon(Icons.lock_open_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 14),
          Text('Abrir caja', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Opcional: ¿con cuánto efectivo empiezas hoy?\nAsí el cuadre te sale exacto.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13.5, color: AppColors.textMuted)),
          const SizedBox(height: 18),
          TextField(
            controller: ctrl,
            autofocus: true,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
            onChanged: (_) => setS(() {}),
            style: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.w800),
            decoration: const InputDecoration(
              prefixText: 'RD\$ ',
              hintText: '0',
            ),
          ),
          if (sugerido != null && sugerido > 0) ...[
            const SizedBox(height: 6),
            Text('Sugerido: lo que contaste en el último cuadre',
                style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity, height: 52,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pop(sCtx, true),
              icon: const Icon(Icons.lock_open_rounded),
              label: Text('Abrir caja', style: GoogleFonts.poppins(
                  fontSize: 15, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(sCtx, false),
            child: Text('Cancelar', style: GoogleFonts.poppins(color: AppColors.textMuted)),
          ),
        ]),
      )),
    );
    final monto = double.tryParse(ctrl.text) ?? 0;
    Future.delayed(const Duration(milliseconds: 500), ctrl.dispose);
    if (abrir == true) {
      await CajaService.abrir(monto);
      if (mounted) setState(() => _cajaAbierta = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Caja abierta con ${AppFormatters.moneda(monto)} ✅'),
          backgroundColor: AppColors.success,
        ));
      }
    }
  }

  @override
  void dispose() {
    _debounceSearch?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }
Future<void> _agregarClienteRapido() async {
    final nombreCtrl = TextEditingController();
    final telefonoCtrl = TextEditingController();
    
    final resultado = await showDialog<Map<String, String>>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Nuevo cliente',
            style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: nombreCtrl,
            style: const TextStyle(fontFamily: 'Poppins'),
            decoration: const InputDecoration(
              labelText: 'Nombre *',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: telefonoCtrl,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontFamily: 'Poppins'),
            decoration: const InputDecoration(
              labelText: 'Teléfono',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, null),
            child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              if (nombreCtrl.text.trim().isEmpty) return;
              Navigator.pop(dCtx, {
                'nombre': nombreCtrl.text.trim(),
                'telefono': telefonoCtrl.text.trim(),
              });
            },
            child: Text('Guardar',
                style: TextStyle(color: AppColors.primary,
                    fontWeight: FontWeight.w700))),
        ],
      ),
    );
    // Liberar los campos DESPUÉS de que el diálogo termine de cerrarse
    // (si se liberan antes, la animación de cierre los usa y la app se cae)
    Future.delayed(const Duration(milliseconds: 500), () {
      nombreCtrl.dispose();
      telefonoCtrl.dispose();
    });

    if (resultado != null) {
      try {
        final cliente = await ClienteService.guardarCliente(ClienteModel(
          id: '',
          empresaId: '',
          nombre: resultado['nombre']!,
          telefono: resultado['telefono']!.isEmpty 
              ? null : resultado['telefono'],
        ));
       await _cargarClientes();
        // Seleccionar el cliente recién creado y continuar con la venta
        final clienteNuevo = _clientesDemo.firstWhere(
            (c) => c['nombre'] == resultado['nombre'],
            orElse: () => _clientesDemo.isNotEmpty ? _clientesDemo.last : {'id': '', 'nombre': ''});

        if (clienteNuevo['id']!.isEmpty) return;

        final totalAntes = _total; // guardar antes de limpiar
        final pagadoAntes = _montoIngresadoTemp;
        final itemsVenta1 = List<_ItemCarrito>.from(_carrito);
        await VentaService.registrarVenta(
          items: _carrito.map((i) => {
            'producto': i.producto,
            'cantidad': i.cantidad,
          }).toList(),
          tipoPago: 'fiado',
          clienteId: clienteNuevo['id'],
          montoPagado: pagadoAntes,
          descuento: 0,
        );
        _actualizarStockLocal(itemsVenta1);
        setState(() {
          _carrito.clear();
            _carritoMap.clear();
            _clienteSeleccionado = null;
          _tipoPago = 'efectivo';
          _montoIngresadoTemp = 0;
        });
        _imprimirFacturaVenta(items: itemsVenta1, tipoPago: 'fiado', total: totalAntes, montoPagado: pagadoAntes);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('¡Venta registrada! ${resultado['nombre']} debe ${AppFormatters.moneda(totalAntes - pagadoAntes)}'),
            backgroundColor: AppColors.success,
          ));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo registrar la venta: $e'),
            backgroundColor: AppColors.danger,
          ));
        }
      }
    }
  }
 Future<void> _imprimirFacturaVenta({
    required List<_ItemCarrito> items,
    required String tipoPago,
    required double total,
    required double montoPagado,
    double descuento = 0,
  }) async {
    if (!PrinterService.hasPrinter) return; // sin impresora, flujo normal

    // Nombre del negocio
    String nombreNegocio = 'Mi Negocio';
    try {
      final empresaId = await SupabaseService.getEmpresaId();
      if (empresaId != null) {
        final res = await SupabaseService.client
            .from('empresas').select('nombre').eq('id', empresaId).single();
        nombreNegocio = res['nombre'] ?? 'Mi Negocio';
      }
    } catch (_) {}

    final ahora = DateTime.now();
    final fecha = '${ahora.day.toString().padLeft(2,'0')}/${ahora.month.toString().padLeft(2,'0')}/${ahora.year}';
    final hora  = '${ahora.hour.toString().padLeft(2,'0')}:${ahora.minute.toString().padLeft(2,'0')}';

    final result = await PrinterService.printReceipt(
      empresaNombre: nombreNegocio,
      fecha: fecha,
      hora: hora,
      items: items.map((i) => {
        'nombre':   i.producto.nombre,
        'cantidad': i.cantidad.toInt(),
        'subtotal': i.subtotal.toStringAsFixed(0),
      }).toList(),
      tipoPago: tipoPago,
      total: total,
      montoPagado: montoPagado,
      descuento: descuento,
    );

    if (!result.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('🖨️ ${result.error}'),
        backgroundColor: Colors.orange,
        duration: const Duration(seconds: 4),
      ));
    }
  }


 Future<void> _cargarProductos() async {
    setState(() => _loading = true);
    try {
      final productos = await InventarioService.getProductos();
      if (mounted) {
        setState(() {
          _productos = productos;
          _filtrados = productos;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Descuenta el stock en memoria después de una venta sin recargar de red
  void _actualizarStockLocal(List<_ItemCarrito> vendidos) {
    final Map<String, double> vendidoMap = {
      for (final i in vendidos) i.producto.id: i.cantidad
    };
    setState(() {
      _productos = _productos.map((p) {
        final qty = vendidoMap[p.id];
        if (qty == null) return p;
        return p.copyWith(stockActual: (p.stockActual - qty).clamp(0.0, double.infinity));
      }).toList();
      // Mantener el filtro actual
      final q = _searchCtrl.text.trim().toLowerCase();
      _filtrados = q.isEmpty
          ? _productos
          : _productos.where((p) =>
              p.nombre.toLowerCase().contains(q) ||
              (p.codigoBarras ?? '').contains(q)).toList();
    });
  }

  Future<void> _escanearProducto() async {
    final codigo = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => const ScannerScreen(titulo: 'Escanear producto')));
    if (codigo == null || !mounted) return;

    // Buscar por código de barras exacto
    final encontrado = _productos.cast<dynamic>().firstWhere(
      (p) => (p.codigoBarras ?? '').trim() == codigo.trim(),
      orElse: () => null,
    );

    if (encontrado != null) {
      _agregar(encontrado);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('✅ ${encontrado.nombre} agregado al carrito'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF4CAF50),
      ));
    } else {
      // No encontrado — llenar el buscador para que el usuario lo seleccione
      setState(() {
        _searchCtrl.text = codigo;
        _buscar(codigo);
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Código "$codigo" — selecciona el producto de la lista'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ));
    }
  }

  void _buscar(String q) {
    _debounceSearch?.cancel();
    _debounceSearch = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      // ── Auto-agregar si coincide exactamente con un código de barras ──
      // La pistola Bluetooth envía el código completo de golpe
      if (q.trim().isNotEmpty) {
        final porCodigo = _productos.cast<dynamic>().firstWhere(
          (p) => (p.codigoBarras ?? '').trim() == q.trim(),
          orElse: () => null,
        );
        if (porCodigo != null) {
          _agregar(porCodigo);
          _searchCtrl.clear();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('✅ ${porCodigo.nombre} agregado'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 1),
            backgroundColor: const Color(0xFF4CAF50),
          ));
          setState(() => _filtrados = _productos);
          return;
        }
      }
      final lower = q.toLowerCase();
      setState(() {
        _filtrados = q.isEmpty
            ? _productos
            : _productos.where((p) =>
                p.nombre.toLowerCase().contains(lower)).toList();
      });
    });
  }

  void _agregar(ProductoModel p) {
    if (p.precioVenta <= 0 && !p.id.startsWith('tmp_')) {
      _ponerPrecioYAgregar(p);
      return;
    }
    final idx = _carritoMap[p.id];
    final cantActual = idx != null ? _carrito[idx].cantidad : 0;
    if (p.controlaStock && cantActual >= p.stockActual) {
      _mostrarSinStock(p);
      return;
    }
    setState(() {
      if (idx != null) {
        _carrito[idx].cantidad++;
      } else {
        _carritoMap[p.id] = _carrito.length;
        _carrito.add(_ItemCarrito(producto: p));
      }
    });
    HapticFeedback.lightImpact();
  }

  void _mostrarSinStock(ProductoModel p) {
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.inventory_2_outlined, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              p.stockActual <= 0
                  ? '${p.nombre} está agotado'
                  : 'Solo hay ${p.stockActual.toInt()} ${p.stockActual == 1 ? "unidad" : "unidades"} de ${p.nombre}',
              style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ]),
        backgroundColor: const Color(0xFFD97706),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  void _cambiarCantidad(int idx, double nueva) {
    if (idx < 0 || idx >= _carrito.length) return;
    setState(() {
      if (nueva <= 0) {
        final prodId = _carrito[idx].producto.id;
        _carrito.removeAt(idx);
        _carritoMap.remove(prodId);
        // Reconstruir mapa de índices tras remoción
        for (int i = idx; i < _carrito.length; i++) {
          _carritoMap[_carrito[i].producto.id] = i;
        }
      } else {
        _carrito[idx].cantidad = nueva;
      }
    });
  }
Future<void> _cargarClientes() async {
    try {
      final clientes = await ClienteService.getClientes();
      setState(() {
        _clientesDemo = clientes.map((c) => {
          'id': c.id,
          'nombre': c.nombre,
        }).toList();
        _clientesFiltrados = _clientesDemo;
      });
    } catch (_) {}
  }
  @override
  Widget build(BuildContext context) {
    final esTablet = R.isTablet(context);
    final appBar = AppBar(
      title: const Text('Nueva venta'),
      actions: [
        // Caja: opcional. Cerrada → botón para abrirla con fondo inicial
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: _cajaAbierta
              ? Tooltip(
                  message: 'Caja abierta',
                  child: Icon(Icons.lock_open_rounded, color: AppColors.success, size: 22))
              : TextButton.icon(
                  onPressed: _mostrarAbrirCaja,
                  icon: const Icon(Icons.lock_outline_rounded, size: 18),
                  label: Text('Abrir caja', style: GoogleFonts.poppins(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.textMuted,
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                ),
        ),
        IconButton(
          icon: const Icon(Icons.qr_code_scanner_rounded),
          tooltip: 'Escanear producto',
          onPressed: _escanearProducto,
        ),
        IconButton(
          icon: const Icon(Icons.history_rounded),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const HistorialVentasScreen())),
        ),
        if (_carrito.isNotEmpty)
          TextButton(
            onPressed: () => setState(() { _carrito.clear(); _carritoMap.clear(); }),
            child: Text('Limpiar', style: GoogleFonts.poppins(
                color: AppColors.danger, fontWeight: FontWeight.w600)),
          ),
        if (_carrito.isNotEmpty && !esTablet)
          TextButton.icon(
            onPressed: _verCarrito,
            icon: const Icon(Icons.shopping_cart_rounded, size: 18),
            label: Text('$_totalItems', style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700)),
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
          ),
      ],
    );

    if (esTablet) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: appBar,
        body: Row(children: [
          // Left: product grid (60%)
          Expanded(
            flex: 6,
            child: Column(children: [
              const GuiaModuloBanner(modulo: 'pos'),
              _buildBuscador(),
              Expanded(child: _buildGridProductos()),
            ]),
          ),
          const VerticalDivider(thickness: 1, width: 1),
          // Right: always-visible cart (40%)
          SizedBox(
            width: 320,
            child: _buildCarritoPanel(),
          ),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: appBar,
      body: Column(children: [
        const GuiaModuloBanner(modulo: 'pos'),
        _buildBuscador(),
        Expanded(child: _buildGridProductos()),
        if (_carrito.isNotEmpty) _buildFooter(),
      ]),
    );
  }

  // Tablet: always-visible cart panel on the right
  Widget _buildCarritoPanel() {
    return Container(
      color: AppColors.surface,
      child: Column(children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
          ),
          child: Row(children: [
            Icon(Icons.shopping_cart_rounded, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text('Carrito', style: GoogleFonts.poppins(
                fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const Spacer(),
            if (_carrito.isNotEmpty)
              Text('$_totalItems items', style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
        // Cart items
        Expanded(
          child: _carrito.isEmpty
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.shopping_cart_outlined, size: 48, color: AppColors.textMuted),
                  const SizedBox(height: 12),
                  Text('Carrito vacío', style: GoogleFonts.poppins(
                      fontSize: 14, color: AppColors.textMuted)),
                ]),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _carrito.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _CarritoItem(
                  item: _carrito[i],
                  onCambiar: (n) {
                    final stock = _carrito[i].producto.stockActual;
                    if (_carrito[i].producto.controlaStock && n > stock) { _mostrarSinStock(_carrito[i].producto); return; }
                    _cambiarCantidad(i, n);
                  },
                  onEliminar: () => _cambiarCantidad(i, 0),
                ),
              ),
        ),
        // Footer with payment type + total + cobrar
        if (_carrito.isNotEmpty) _buildFooter(),
      ]),
    );
  }

  void _verCarrito() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          height: MediaQuery.of(context).size.height * 0.6,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(children: [
            // ── Header ──────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(children: [
                Text('Carrito', style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('$_totalItems items', style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.textMuted)),
              ]),
            ),
            const Divider(height: 1),
            // ── Lista de productos ───────────────────────────────
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _carrito.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _CarritoItem(
                item: _carrito[i],
                onCambiar: (n) {
                  final stock = _carrito[i].producto.stockActual;
                  if (_carrito[i].producto.controlaStock && n > stock) {
                    _mostrarSinStock(_carrito[i].producto);
                    return;
                  }
                  _cambiarCantidad(i, n);
                  setModal(() {});
                  if (_carrito.isEmpty) Navigator.pop(ctx);
                },
                onEliminar: () {
                  _cambiarCantidad(i, 0);
                  setModal(() {});
                  if (_carrito.isEmpty) Navigator.pop(ctx);
                },
              ),
            )),
            // ── Footer con total ─────────────────────────────────
            const Divider(height: 1),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Row(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Total a pagar', style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.textMuted)),
                  Text(AppFormatters.moneda(_total),
                      style: GoogleFonts.poppins(
                          fontSize: 22, fontWeight: FontWeight.w800,
                          color: AppColors.primary)),
                ]),
                const Spacer(),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _mostrarCobro();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Cobrar', style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }



  Widget _buildBuscador() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _searchCtrl,
            onChanged: _buscar,
            style: GoogleFonts.poppins(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Buscar...',
              hintStyle: GoogleFonts.poppins(fontSize: 13),
              prefixIcon: Icon(Icons.search_rounded,
                  color: AppColors.textMuted, size: 20),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Vender algo que no está en el inventario (se guarda solo)
        Material(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: _ventaRapida,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.add_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 4),
                Text('Artículo', style: GoogleFonts.poppins(
                    color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  /// Vender un artículo escrito a mano. Si no existe en el inventario,
  /// se crea solo; la próxima vez aparece como sugerencia con su precio.
  Future<void> _ventaRapida() async {
    final nombreCtrl = TextEditingController(text: _searchCtrl.text.trim());
    final precioCtrl = TextEditingController();
    ProductoModel? elegido;
    bool guardarEnInventario = true; // el usuario decide

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sCtx) => StatefulBuilder(builder: (sCtx, setS) {
        final precio = double.tryParse(precioCtrl.text.replaceAll(',', '.')) ?? 0;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 16, 20,
              20 + MediaQuery.of(sCtx).viewInsets.bottom + MediaQuery.of(sCtx).padding.bottom),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(color: AppColors.cardBorder, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text('Vender un artículo', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('Escribe lo que vendiste y su precio.',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 16),
            CampoArticulo(
              controller: nombreCtrl,
              autofocus: true,
              style: GoogleFonts.poppins(fontSize: 15),
              decoration: const InputDecoration(
                labelText: '¿Qué vendiste?',
                hintText: 'Ej: Nevera, Arroz, Corte de pelo…',
                prefixIcon: Icon(Icons.sell_outlined),
              ),
              onChanged: (_) => setS(() => elegido = null),
              onSeleccionado: (p) => setS(() {
                elegido = p;
                if (p.precioVenta > 0) precioCtrl.text = p.precioEfectivo.toStringAsFixed(2);
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: precioCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
              style: GoogleFonts.poppins(fontSize: 15),
              onChanged: (_) => setS(() {}),
              decoration: const InputDecoration(
                labelText: 'Precio',
                prefixText: 'RD\$ ',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
            ),
            // Guardar o no en el inventario (solo si es un artículo nuevo)
            if (elegido == null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setS(() => guardarEnInventario = !guardarEnInventario),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Icon(Icons.inventory_2_outlined, size: 20,
                        color: guardarEnInventario ? AppColors.primary : AppColors.textMuted),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Guardar en mi inventario', style: GoogleFonts.poppins(
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                      Text(guardarEnInventario
                              ? 'La próxima vez te lo sugiero con su precio'
                              : 'Solo para esta venta, no se guarda',
                          style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.textMuted)),
                    ])),
                    Switch(
                      value: guardarEnInventario,
                      onChanged: (v) => setS(() => guardarEnInventario = v),
                    ),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity, height: 50,
              child: ElevatedButton.icon(
                onPressed: (nombreCtrl.text.trim().isEmpty || precio <= 0)
                    ? null : () => Navigator.pop(sCtx, true),
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: Text('Agregar a la venta',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ]),
        );
      }),
    );

    final nombre = nombreCtrl.text.trim();
    final precio = double.tryParse(precioCtrl.text.replaceAll(',', '.')) ?? 0;
    // Liberar después de la animación de cierre
    Future.delayed(const Duration(milliseconds: 500), () {
      nombreCtrl.dispose();
      precioCtrl.dispose();
    });
    if (ok != true || nombre.isEmpty || precio <= 0) return;

    ProductoModel? prod;
    if (elegido != null) {
      prod = elegido;
    } else if (guardarEnInventario) {
      prod = await InventarioService.obtenerOCrear(nombre: nombre, precio: precio);
    } else {
      // Artículo de una sola vez: no se guarda en el inventario
      prod = ProductoModel(
        id: 'tmp_${DateTime.now().microsecondsSinceEpoch}',
        empresaId: '',
        nombre: nombre[0].toUpperCase() + nombre.substring(1),
        precioVenta: precio,
        stockMinimo: -1, // sin control de cantidad
      );
    }
    if (prod == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo agregar el artículo'), backgroundColor: AppColors.danger));
      }
      return;
    }
    // Si cambió el precio para esta venta, usar el que escribió
    if ((prod.precioEfectivo - precio).abs() > 0.009) {
      prod = prod.copyWith(precioVenta: precio);
    }
    if (!mounted) return;
    final esTemporal = prod.id.startsWith('tmp_');
    setState(() {
      if (!esTemporal && !_productos.any((p) => p.id == prod!.id)) {
        _productos.insert(0, prod!);
      }
      _searchCtrl.clear();
      _filtrados = List.from(_productos);
    });
    _agregar(prod);
  }

  Widget _buildGridProductos() {
    if (_loading) return Center(
        child: CircularProgressIndicator(color: AppColors.primary));
    if (_filtrados.isEmpty) return _buildEmptyInventario();
    final cols = R.cols(context, phone: 2, tablet: 4);
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: 1.3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: _filtrados.length,
    itemBuilder: (_, i) {
        final pid = _filtrados[i].id;
        final carritoIdx = _carritoMap[pid];
        final cantidad = carritoIdx != null ? _carrito[carritoIdx].cantidad.toInt() : 0;
       return _ProdCard(
          producto: _filtrados[i],
          enCarrito: cantidad > 0,
          cantidadEnCarrito: cantidad,
          onTap: () => _agregar(_filtrados[i]),
          onMas: () => _agregar(_filtrados[i]),
          onMenos: () => _cambiarCantidad(
            _carritoMap[_filtrados[i].id] ?? -1,
            cantidad - 1,
          ),
        );
      },
    );
  }



  Widget _buildEmptyInventario() {
    final buscando = _searchCtrl.text.trim().isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              buscando ? Icons.search_off_rounded : Icons.inventory_2_outlined,
              size: 56, color: AppColors.primary.withValues(alpha: 0.5)),
          ),
          const SizedBox(height: 20),
          Text(
            buscando ? 'Sin resultados' : 'Sin productos en inventario',
            style: TextStyle(
                fontFamily: 'Poppins', fontSize: 16,
                fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            buscando
                ? 'No encontramos productos que coincidan con "${_searchCtrl.text.trim()}".'
                : 'Agrega productos en el inventario para comenzar a vender.',
            style: TextStyle(
                fontFamily: 'Poppins', fontSize: 13,
                color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          if (!buscando) ...[
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _ventaRapida,
              icon: const Icon(Icons.sell_outlined),
              label: const Text('Vender un artículo',
                  style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.add_box_outlined),
              label: const Text('Ir al inventario',
                  style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _buildFooter() {
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + navBottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Tipo de pago
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _PagoBtn('Efectivo', Icons.payments_outlined, 'efectivo', _tipoPago,
                (v) => setState(() => _tipoPago = v)),
            const SizedBox(width: 6),
            _PagoBtn('Tarjeta', Icons.credit_card_rounded, 'tarjeta', _tipoPago,
                (v) => setState(() => _tipoPago = v)),
            const SizedBox(width: 6),
            _PagoBtn('Transfer.', Icons.account_balance_rounded,
                'transferencia', _tipoPago,
                (v) => setState(() => _tipoPago = v)),
            const SizedBox(width: 6),
            _PagoBtn('Fiado', Icons.handshake_outlined, 'fiado', _tipoPago,
                (v) => setState(() => _tipoPago = v)),
          ]),
        ),
        const SizedBox(height: 10),
        // Total y cobrar
        Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Total', style: GoogleFonts.poppins(
                fontSize: 12, color: AppColors.textMuted)),
            Text(AppFormatters.moneda(_total), style: GoogleFonts.poppins(
                fontSize: 20, fontWeight: FontWeight.w700,
                color: AppColors.primary)),
          ]),
          const SizedBox(width: 16),
          Expanded(child: SizedBox(
           height: 52,
            child: ElevatedButton(
              onPressed: () => _mostrarCobro(),
              child: Text('Cobrar', style: GoogleFonts.poppins(
                  fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          )),
        ]),
      ]),
    );
  }

  Future<void> _mostrarCobro() async {
    final ctrl = TextEditingController(
        text: _tipoPago == 'efectivo' ? _total.toStringAsFixed(2) : '');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 24,
            top: 24, left: 24, right: 24,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(color: AppColors.cardBorder,
                    borderRadius: BorderRadius.circular(2))),
            Text('Confirmar cobro', style: GoogleFonts.poppins(
                fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                Text('Total a cobrar', style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.primary)),
                const SizedBox(height: 6),
                Text(AppFormatters.moneda(_total), style: GoogleFonts.poppins(
                    fontSize: 32, fontWeight: FontWeight.w700,
                    color: AppColors.primary)),
              ]),
            ),
           if (_tipoPago == 'fiado') ...[
  const SizedBox(height: 16),
  const Text('Seleccionar cliente',
      style: TextStyle(fontFamily: 'Poppins',
          fontSize: 14, fontWeight: FontWeight.w600)),
  const SizedBox(height: 8),
  TextField(
    decoration: const InputDecoration(
      hintText: 'Buscar cliente...',
      prefixIcon: Icon(Icons.search_rounded),
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    onChanged: (q) => setModal(() {
      _clientesFiltrados = _clientesDemo.where((c) =>
          c['nombre']!.toLowerCase().contains(q.toLowerCase())).toList();
    }),
  ),
  const SizedBox(height: 8),
              GestureDetector(
                onTap: () async {
                  Navigator.pop(ctx);
                  await _agregarClienteRapido();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primary),
                  ),
                  child: Row(children: [
                    Icon(Icons.person_add_rounded,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 8),
                    Text('+ Nuevo cliente',
                        style: GoogleFonts.poppins(fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary)),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
  const SizedBox(height: 8),
 SizedBox(
    height: 120,
    child: ListView.builder(
      itemCount: _clientesFiltrados.length,
      itemBuilder: (_, i) {
        final c = _clientesFiltrados[i];
        final sel = _clienteSeleccionado == c['id'];
        return GestureDetector(
          onTap: () => setModal(() => _clienteSeleccionado = c['id']),
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: sel ? AppColors.primarySurface : AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: sel ? AppColors.primary : AppColors.cardBorder,
                width: sel ? 1.5 : 1,
              ),
            ),
            child: Row(children: [
              CircleAvatar(radius: 16,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  child: Text(c['nombre']![0],
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary))),
              const SizedBox(width: 10),
              Expanded(child: Text(c['nombre']!,
                  style: const TextStyle(fontFamily: 'Poppins',
                      fontSize: 13, fontWeight: FontWeight.w500))),
              if (sel) Icon(Icons.check_circle_rounded,
                  color: AppColors.primary, size: 18),
            ]),
          ),
        );
      },
    ),
  ),
],
            if (_tipoPago == 'efectivo') ...[
              const SizedBox(height: 16),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                onChanged: (_) => setModal(() {}),
                style: GoogleFonts.poppins(fontSize: 16),
                decoration: InputDecoration(
                  labelText: 'Monto recibido',
                  prefixText: 'RD\$ ',
                  suffixIcon: ctrl.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.cancel_rounded,
                              color: AppColors.textMuted, size: 20),
                          onPressed: () => setModal(() => ctrl.clear()),
                          splashRadius: 18,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Builder(builder: (_) {
                final recibido = double.tryParse(ctrl.text) ?? 0;
                final cambio = recibido - _total;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: cambio >= 0
                        ? AppColors.successSurface : AppColors.dangerSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Cambio', style: GoogleFonts.poppins(
                          fontSize: 14, fontWeight: FontWeight.w600,
                          color: cambio >= 0
                              ? AppColors.success : AppColors.danger)),
                      Text(AppFormatters.moneda(cambio >= 0 ? cambio : 0),
                          style: GoogleFonts.poppins(fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: cambio >= 0
                                  ? AppColors.success : AppColors.danger)),
                    ],
                  ),
                );
              }),
            ],
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, height: 50,
              child: ElevatedButton(
              onPressed: _procesandoVenta ? null : () async {
                 if (_procesandoVenta) return;
                 setState(() => _procesandoVenta = true);
                 try {
                 final montoIngresado = ctrl.text.trim().isEmpty ? 0.0 : (double.tryParse(ctrl.text) ?? _total);
                  
                  // Si el monto es menor al total
                  if (_tipoPago == 'efectivo' && montoIngresado <= 0) {
                    // Monto 0 = regalo/descuento total
                    Navigator.pop(ctx);
                    final opcion = await showDialog<String>(
                      context: context,
                      builder: (_) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        title: const Text('¿Cómo registrar esto?',
                            style: TextStyle(fontFamily: 'Poppins',
                                fontWeight: FontWeight.w700)),
                        content: Text(
                          'El monto es RD\$0. ¿Es un regalo o va a fiado?',
                          style: const TextStyle(fontFamily: 'Poppins')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'cancelar'),
                            child: Text('Cancelar',
                                style: TextStyle(color: AppColors.textMuted)),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'descuento'),
                            child: Text('🎁 Regalo',
                                style: TextStyle(color: AppColors.warning,
                                    fontWeight: FontWeight.w700)),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'fiado'),
                            child: Text('🤝 Fiado',
                                style: TextStyle(color: AppColors.colorFiado,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    );
                    if (opcion == null || opcion == 'cancelar') return;
                    _montoIngresadoTemp = 0;
                    if (opcion == 'fiado') {
                      if (_clienteSeleccionado == null) {
                        // pedir cliente
                      }
                      setState(() => _tipoPago = 'fiado');
                    }
                    final totalV2 = _total;
                    final itemsV2 = List<_ItemCarrito>.from(_carrito);
                    await VentaService.registrarVenta(
                      items: _carrito.map((i) => {
                        'producto': i.producto,
                        'cantidad': i.cantidad,
                      }).toList(),
                      tipoPago: opcion == 'fiado' ? 'fiado' : 'efectivo',
                      clienteId: _clienteSeleccionado,
                      montoPagado: 0,
                      descuento: opcion == 'descuento' ? _total : 0,
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      final vendidos = List<_ItemCarrito>.from(_carrito);
                      setState(() { _carrito.clear(); _carritoMap.clear(); _clienteSeleccionado = null; _tipoPago = 'efectivo'; });
                      _actualizarStockLocal(vendidos);
                      _imprimirFacturaVenta(items: itemsV2, tipoPago: opcion == 'fiado' ? 'fiado' : 'efectivo', total: totalV2, montoPagado: 0, descuento: opcion == 'descuento' ? totalV2 : 0);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(opcion == 'fiado'
                            ? '¡Registrado en fiado!'
                            : '¡Regalo registrado!'),
                        backgroundColor: AppColors.success,
                      ));
                    }
                    return;
                  } else if (_tipoPago == 'efectivo' && montoIngresado < _total) {
                    Navigator.pop(ctx);
                    final faltante = _total - montoIngresado;
                    _montoIngresadoTemp = montoIngresado;
                    final opcion = await showDialog<String>(
                      context: context,
                      builder: (_) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        title: const Text('Pago incompleto',
                            style: TextStyle(fontFamily: 'Poppins',
                                fontWeight: FontWeight.w700)),
                        content: Text(
                          'Faltan ${AppFormatters.moneda(faltante)} para completar el pago.\n\n¿Qué deseas hacer?',
                          style: const TextStyle(fontFamily: 'Poppins')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'cancelar'),
                            child: Text('Cancelar',
                                style: TextStyle(color: AppColors.textMuted)),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'descuento'),
                            child: Text('Descuento',
                                style: TextStyle(color: AppColors.warning,
                                    fontWeight: FontWeight.w700)),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, 'fiado'),
                            child: Text('Fiado',
                                style: TextStyle(color: AppColors.colorFiado,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    );
                    if (opcion == null || opcion == 'cancelar') return;
                    // PIN requerido para descuentos
                    if (opcion == 'descuento') {
                      final pinOk = await mostrarDialogoPinRapido(context,
                          titulo: 'Autorizar descuento');
                      if (!pinOk) return;
                    }
                  if (opcion == 'fiado') {
      // Si no tiene cliente seleccionado, pedir que elija uno
      if (_clienteSeleccionado == null) {
        final clienteElegido = await showDialog<String>(
          context: context,
          builder: (_) => AlertDialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            title: const Text('Seleccionar cliente',
                style: TextStyle(fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: double.maxFinite,
              height: 300,
              child: ListView.builder(
                itemCount: _clientesDemo.length,
                itemBuilder: (_, i) {
                  final c = _clientesDemo[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.colorFiado.withValues(alpha: 0.1),
                      child: Text(c['nombre']![0],
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontWeight: FontWeight.w700,
                              color: AppColors.colorFiado)),
                    ),
                    title: Text(c['nombre']!,
                        style: const TextStyle(fontFamily: 'Poppins',
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    onTap: () => Navigator.pop(context, c['id']),
                  );
                },
              ),
            ),
           actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text('Cancelar')),
              TextButton(
                onPressed: () async {
                  Navigator.pop(context, null);
                  await _agregarClienteRapido();
                },
                child: Text('+ Nuevo cliente',
                    style: TextStyle(color: AppColors.primary,
                        fontWeight: FontWeight.w700))),
            ],
          ),
        );
        if (clienteElegido == null) return;
        _clienteSeleccionado = clienteElegido;
      }
      setState(() => _tipoPago = 'fiado');
    }
                    // Si es descuento, el monto ingresado es el total a cobrar
                    final totalV3 = _total;
                    final itemsV3 = List<_ItemCarrito>.from(_carrito);
                    await VentaService.registrarVenta(
                      items: _carrito.map((i) => {
                        'producto': i.producto,
                        'cantidad': i.cantidad,
                      }).toList(),
                      tipoPago: opcion == 'fiado' ? 'fiado' : 'efectivo',
                      clienteId: _clienteSeleccionado,
                      montoPagado: montoIngresado,
                      descuento: opcion == 'descuento' ? faltante : 0,
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      final vendidos = List<_ItemCarrito>.from(_carrito);
                      setState(() { _carrito.clear(); _carritoMap.clear(); _clienteSeleccionado = null; _tipoPago = 'efectivo'; });
                      _actualizarStockLocal(vendidos);
                      _imprimirFacturaVenta(items: itemsV3, tipoPago: opcion == 'fiado' ? 'fiado' : 'efectivo', total: totalV3, montoPagado: montoIngresado, descuento: opcion == 'descuento' ? faltante : 0);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(opcion == 'fiado'
                            ? '¡Venta registrada en fiado!'
                            : '¡Venta con descuento registrada!'),
                        backgroundColor: AppColors.success,
                      ));
                    }
                    return;
                  }

                  Navigator.pop(ctx);
                  final totalV4 = _total;
                  final itemsV4 = List<_ItemCarrito>.from(_carrito);
                  final montoV4 = _tipoPago == 'fiado' ? 0.0 : (double.tryParse(ctrl.text) ?? _total);
                  await VentaService.registrarVenta(
                    items: _carrito.map((i) => {
                      'producto': i.producto,
                      'cantidad': i.cantidad,
                    }).toList(),
                    tipoPago: _tipoPago,
                    clienteId: _clienteSeleccionado,
                    montoPagado: montoV4,
                  );
                  if (context.mounted) {
                    final vendidos = List<_ItemCarrito>.from(_carrito);
                    setState(() { _carrito.clear(); _carritoMap.clear(); _clienteSeleccionado = null; _tipoPago = 'efectivo'; });
                    _actualizarStockLocal(vendidos);
                    _imprimirFacturaVenta(items: itemsV4, tipoPago: _tipoPago, total: totalV4, montoPagado: montoV4);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('¡Venta registrada!',
                          style: GoogleFonts.poppins()),
                      backgroundColor: AppColors.success,
                    ));
                  }
                 } finally {
                   if (mounted) setState(() => _procesandoVenta = false);
                 }
                },
                child: Text('Confirmar venta', style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
            ),  // SingleChildScrollView
        ),
      ),
    );
    // Esperar a que termine la animación de cierre antes de disponer
    // (evita _dependents.isEmpty assertion en Flutter framework)
    Future.delayed(const Duration(milliseconds: 350), ctrl.dispose);
  }
}

// ============================================================
// WIDGETS
// ============================================================

class _ProdCard extends StatelessWidget {
  final ProductoModel producto;
  final bool enCarrito;
  final int cantidadEnCarrito;
  final VoidCallback onTap;
  final VoidCallback onMas;
  final VoidCallback onMenos;
  const _ProdCard({required this.producto,
      required this.enCarrito,
      required this.cantidadEnCarrito,
      required this.onTap,
      required this.onMas,
      required this.onMenos});

  static const _verde  = Color(0xFF16A34A);
  static const _rojo   = Color(0xFFDC2626);

  @override
  Widget build(BuildContext context) {
    final agotado = producto.controlaStock &&
        (producto.sinStock || cantidadEnCarrito >= producto.stockActual);

    // ── Foto / ícono (con badge de oferta encima si aplica) ──────
    Widget fotoBase = Container(
      width: 52, height: 52,
      decoration: BoxDecoration(
        color: AppColors.colorVentas.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10)),
      child: producto.fotoUrl != null
          ? ClipRRect(borderRadius: BorderRadius.circular(10),
              child: producto.fotoUrl!.startsWith('http')
                  ? CachedNetworkImage(imageUrl: producto.fotoUrl!, fit: BoxFit.cover,
                      memCacheWidth: 200,
                      fadeInDuration: const Duration(milliseconds: 150),
                      errorWidget: (_, __, ___) => Icon(
                          Icons.inventory_2_rounded, color: AppColors.colorVentas, size: 26))
                  : Image.file(File(producto.fotoUrl!), fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                          Icons.inventory_2_rounded, color: AppColors.colorVentas, size: 26)))
          : Icon(Icons.inventory_2_rounded, color: AppColors.colorVentas, size: 26),
    );
    // Badge de oferta en esquina inferior izquierda de la foto
    Widget foto = producto.enOferta && !enCarrito
        ? Stack(clipBehavior: Clip.none, children: [
            fotoBase,
            Positioned(
              bottom: -4, left: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: _rojo,
                  borderRadius: BorderRadius.circular(6)),
                child: Text('-${producto.pctDescuento.toStringAsFixed(0)}%',
                    style: const TextStyle(fontFamily: 'Poppins',
                        fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white))),
            ),
          ])
        : fotoBase;

    // ── Contenido de la tarjeta (siempre igual) ──────────────────
    Widget info = Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            foto,
            const Spacer(),
            if (enCarrito)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8)),
                child: Text('$cantidadEnCarrito',
                    style: const TextStyle(fontFamily: 'Poppins',
                        fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)))
            else if (agotado)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(color: AppColors.dangerSurface,
                    borderRadius: BorderRadius.circular(4)),
                child: Text('Agotado', style: GoogleFonts.poppins(
                    fontSize: 8, color: AppColors.danger, fontWeight: FontWeight.w600)))
            else if (producto.controlaStock)
              // Stock siempre visible — el badge de oferta va sobre la foto
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: producto.stockBajo ? AppColors.warning : AppColors.textMuted,
                  borderRadius: BorderRadius.circular(8)),
                child: Text('${producto.stockActual.toInt()}',
                    style: const TextStyle(fontFamily: 'Poppins',
                        fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white))),
          ]),
          const SizedBox(height: 4),
          Text(producto.nombre,
              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600,
                  color: agotado ? AppColors.textMuted : AppColors.textPrimary),
              maxLines: enCarrito ? 1 : 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          // En carrito: precio efectivo solo (sin tachado para no desbordar)
          // Sin carrito: precio tachado + oferta si aplica
          if (!enCarrito && producto.enOferta) ...[
            Text(AppFormatters.moneda(producto.precioVenta),
                style: GoogleFonts.poppins(
                    fontSize: 10, fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                    decoration: TextDecoration.lineThrough)),
            Text(AppFormatters.moneda(producto.precioEfectivo),
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700,
                    color: _rojo)),
          ] else if (producto.precioVenta <= 0)
            Text('Toca y pon precio',
                style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600,
                    color: AppColors.textMuted))
          else
            Text(AppFormatters.moneda(producto.precioEfectivo),
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700,
                    color: agotado ? AppColors.textMuted
                        : (producto.enOferta ? _rojo : AppColors.primary))),
          if (enCarrito) ...[
            const SizedBox(height: 2),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Icon(Icons.remove_rounded, size: 18, color: _rojo.withValues(alpha: 0.7)),
              Icon(Icons.add_rounded,    size: 18, color: _verde.withValues(alpha: 0.7)),
            ]),
          ],
        ],
      ),
    );

    // ══════════════════════════════════════════════════════════════
    // ESTADO NORMAL — tarjeta completa = agregar
    // ══════════════════════════════════════════════════════════════
    if (!enCarrito) {
      return GestureDetector(
        onTap: agotado ? null : onMas,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: info,
        ),
      );
    }

    // ══════════════════════════════════════════════════════════════
    // ESTADO EN CARRITO — mitad izquierda roja / mitad derecha verde
    // ══════════════════════════════════════════════════════════════
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Stack(children: [
          // Fondo dividido: izquierda rojo más oscuro, derecha verde más suave
          Row(children: [
            Expanded(child: Container(color: _rojo.withValues(alpha: 0.22))),
            Expanded(child: Container(color: _verde.withValues(alpha: 0.14))),
          ]),
          // Info encima (no bloquea los taps laterales)
          IgnorePointer(child: info),
          // Toque izquierdo = quitar  |  derecho = agregar
          // HitTestBehavior.opaque es CLAVE: captura taps aunque el widget sea transparente
          Positioned.fill(
            child: Row(children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMenos,
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: agotado ? null : onMas,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CarritoItem extends StatelessWidget {
  final _ItemCarrito item;
  final Function(double) onCambiar;
  final VoidCallback onEliminar;
  const _CarritoItem({required this.item,
      required this.onCambiar, required this.onEliminar});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.cardBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(item.producto.nombre,
              style: GoogleFonts.poppins(fontSize: 12,
                  fontWeight: FontWeight.w600),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
          GestureDetector(onTap: onEliminar,
              child: Icon(Icons.close_rounded,
                  color: AppColors.textMuted, size: 16)),
        ]),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            _Btn(Icons.remove_rounded, () => onCambiar(item.cantidad - 1)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('${item.cantidad.toInt()}',
                  style: GoogleFonts.poppins(fontSize: 14,
                      fontWeight: FontWeight.w700))),
            _Btn(Icons.add_rounded,
              item.producto.controlaStock && item.cantidad >= item.producto.stockActual
                  ? null
                  : () => onCambiar(item.cantidad + 1)),
          ]),
          Text(AppFormatters.moneda(item.subtotal),
              style: GoogleFonts.poppins(fontSize: 13,
                  fontWeight: FontWeight.w700, color: AppColors.primary)),
        ]),
      ]),
    );
  }
}

class _Btn extends StatelessWidget {
  final IconData icon; final VoidCallback? onTap;
  const _Btn(this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? 0.3 : 1.0,
      child: Container(width: 24, height: 24,
          decoration: BoxDecoration(color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.cardBorder)),
          child: Icon(icon, size: 14, color: AppColors.textPrimary)),
    ),
  );
}

class _PagoBtn extends StatelessWidget {
  final String label; final IconData icon;
  final String value, selected;
  final Function(String) onTap;
  const _PagoBtn(this.label, this.icon, this.value,
      this.selected, this.onTap);

  @override
  Widget build(BuildContext context) {
    final sel = selected == value;
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: sel ? AppColors.primary : AppColors.cardBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: sel ? Colors.white : AppColors.textSecondary),
          const SizedBox(width: 4),
          Text(label, style: GoogleFonts.poppins(fontSize: 11,
              fontWeight: FontWeight.w600,
              color: sel ? Colors.white : AppColors.textSecondary)),
        ]),
      ),
    );
  }
}