import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../utils/constants.dart';

class LocalDatabase {
  static Database? _db;

  static Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  static Future<Database> _initDb() async {
    final path = join(await getDatabasesPath(), AppConstants.dbName);
    final db = await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    // Optimizaciones de rendimiento SQLite (con try/catch por seguridad)
    try { await db.execute('PRAGMA journal_mode = WAL'); } catch (_) {}
    try { await db.execute('PRAGMA cache_size = -4000'); } catch (_) {}
    try { await db.execute('PRAGMA synchronous = NORMAL'); } catch (_) {}
    // Las instalaciones nuevas se crean con _onCreate y NUNCA pasan por
    // _onUpgrade, así que les faltaban columnas (ej. carta_disponible) y
    // no podían guardar productos. Se revisa cada vez que abre la app.
    await _asegurarColumnas(db);
    return db;
  }

  /// Columnas agregadas con el tiempo: tabla → {columna: tipo}
  static const Map<String, Map<String, String>> _columnasNuevas = {
    'productos': {
      'es_elaborado': 'INTEGER DEFAULT 0',
      'costo_produccion': 'REAL DEFAULT 0',
      'unidades_producidas': 'REAL DEFAULT 1',
      'precio_oferta': 'REAL',
      'descuento_porcentaje': 'REAL',
      'carta_disponible': 'INTEGER DEFAULT 1',
    },
    'detalle_ventas': {'precio_compra': 'REAL DEFAULT 0'},
    'cierres_dia': {'ganancia_real': 'REAL DEFAULT 0'},
    'encargos': {
      'costo_pedido': 'REAL DEFAULT 0',
      'categoria': 'TEXT',
      'cliente_nombre': 'TEXT',
    },
    'fiados': {
      'cliente_nombre': 'TEXT',
      'cliente_telefono': 'TEXT',
      'detalle': 'TEXT',
    },
    'apartados': {
      'cliente_nombre': 'TEXT',
      'cliente_telefono': 'TEXT',
    },
    'abonos_apartado': {'tipo': "TEXT DEFAULT 'abono'"},
    'recordatorios': {'synced': 'INTEGER DEFAULT 0'},
  };

  /// Agrega las columnas que falten (no toca las que ya existen).
  static Future<void> _asegurarColumnas(Database db) async {
    for (final t in _columnasNuevas.entries) {
      try {
        final info = await db.rawQuery('PRAGMA table_info(${t.key})');
        if (info.isEmpty) continue; // la tabla no existe en este teléfono
        final existentes = info.map((c) => c['name'] as String).toSet();
        for (final c in t.value.entries) {
          if (existentes.contains(c.key)) continue;
          try {
            await db.execute('ALTER TABLE ${t.key} ADD COLUMN ${c.key} ${c.value}');
          } catch (_) {}
        }
      } catch (_) {}
    }
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS empresas (
        id TEXT PRIMARY KEY, nombre TEXT NOT NULL,
        telefono TEXT, whatsapp TEXT, correo TEXT, direccion TEXT,
        moneda TEXT DEFAULT 'DOP', logo_url TEXT, lema TEXT,
        mensaje_recibo TEXT, synced INTEGER DEFAULT 0,
        created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        nombre TEXT NOT NULL, color TEXT DEFAULT '#0F7B5B',
        icono TEXT, synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS productos (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        categoria_id TEXT, nombre TEXT NOT NULL,
        descripcion TEXT, codigo_barras TEXT, foto_url TEXT,
        precio_compra REAL DEFAULT 0, precio_venta REAL NOT NULL,
        stock_actual REAL DEFAULT 0, stock_minimo REAL DEFAULT 5,
        unidad TEXT DEFAULT 'unidad', activo INTEGER DEFAULT 1,
        es_elaborado INTEGER DEFAULT 0,
        costo_produccion REAL DEFAULT 0,
        unidades_producidas REAL DEFAULT 1,
        synced INTEGER DEFAULT 0, created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS clientes (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        nombre TEXT NOT NULL, telefono TEXT, cedula TEXT,
        correo TEXT, direccion TEXT, foto_url TEXT, notas TEXT,
        puntos_fidelidad INTEGER DEFAULT 0,
        limite_credito REAL DEFAULT 0, activo INTEGER DEFAULT 1,
        synced INTEGER DEFAULT 0, created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ventas (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        cliente_id TEXT, usuario_id TEXT, numero_venta INTEGER,
        tipo_pago TEXT DEFAULT 'efectivo',
        subtotal REAL DEFAULT 0, descuento REAL DEFAULT 0,
        itbis REAL DEFAULT 0, total REAL NOT NULL,
        monto_pagado REAL DEFAULT 0, cambio REAL DEFAULT 0,
        estado TEXT DEFAULT 'completada', notas TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS detalle_ventas (
        id TEXT PRIMARY KEY, venta_id TEXT NOT NULL,
        producto_id TEXT, nombre_producto TEXT NOT NULL,
        cantidad REAL NOT NULL, precio_unitario REAL NOT NULL,
        precio_compra REAL DEFAULT 0,
        descuento REAL DEFAULT 0, subtotal REAL NOT NULL,
        created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fiados (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        cliente_id TEXT NOT NULL, venta_id TEXT,
        cliente_nombre TEXT, cliente_telefono TEXT,
        monto_original REAL NOT NULL, saldo_pendiente REAL NOT NULL,
        fecha_limite TEXT, estado TEXT DEFAULT 'activo', notas TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS abonos_fiado (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        fiado_id TEXT NOT NULL, cliente_id TEXT NOT NULL,
        monto REAL NOT NULL, metodo_pago TEXT DEFAULT 'efectivo',
        notas TEXT, usuario_id TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS apartados (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        cliente_id TEXT NOT NULL, usuario_id TEXT,
        cliente_nombre TEXT, cliente_telefono TEXT,
        numero_apartado INTEGER, descripcion TEXT NOT NULL,
        monto_total REAL NOT NULL, monto_pagado REAL DEFAULT 0,
        saldo_pendiente REAL NOT NULL, fecha_estimada TEXT,
        estado TEXT DEFAULT 'activo', notas TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS abonos_apartado (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        apartado_id TEXT NOT NULL, cliente_id TEXT NOT NULL,
        monto REAL NOT NULL, metodo_pago TEXT DEFAULT 'efectivo',
        tipo TEXT DEFAULT 'abono',
        notas TEXT, usuario_id TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS gastos (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        categoria TEXT NOT NULL, descripcion TEXT NOT NULL,
        monto REAL NOT NULL, metodo_pago TEXT DEFAULT 'efectivo',
        fecha TEXT, recibo_url TEXT, notas TEXT, usuario_id TEXT,
        synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS encargos (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        cliente_id TEXT, cliente_nombre TEXT,
        descripcion TEXT NOT NULL,
        cantidad REAL DEFAULT 1, precio_estimado REAL DEFAULT 0,
        costo_pedido REAL DEFAULT 0,
        estado TEXT DEFAULT 'pendiente',
        es_lista_propia INTEGER DEFAULT 0,
        categoria TEXT,
        notas TEXT, synced INTEGER DEFAULT 0,
        created_at TEXT, updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS movimientos_puntos (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        cliente_id TEXT NOT NULL, venta_id TEXT,
        tipo TEXT NOT NULL, puntos INTEGER NOT NULL,
        descripcion TEXT, synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cierres_dia (
        id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
        fecha TEXT NOT NULL,
        total_ventas REAL DEFAULT 0, cantidad_ventas INTEGER DEFAULT 0,
        total_gastos REAL DEFAULT 0, ganancia REAL DEFAULT 0,
        ganancia_real REAL DEFAULT 0,
        efectivo_esperado REAL DEFAULT 0, efectivo_contado REAL DEFAULT 0,
        diferencia REAL DEFAULT 0,
        notas TEXT, synced INTEGER DEFAULT 0, created_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS recordatorios (
        id TEXT PRIMARY KEY,
        empresa_id TEXT NOT NULL,
        titulo TEXT NOT NULL,
        cliente_id TEXT,
        cliente_nombre TEXT,
        fecha TEXT NOT NULL,
        hora TEXT,
        completado INTEGER DEFAULT 0,
        synced INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    // Índices para consultas rápidas por empresa y fecha
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_productos_empresa ON productos(empresa_id, activo)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_ventas_empresa_fecha ON ventas(empresa_id, created_at)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_detalle_venta ON detalle_ventas(venta_id)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_gastos_empresa_fecha ON gastos(empresa_id, created_at)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_fiados_empresa ON fiados(empresa_id, estado)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_clientes_empresa ON clientes(empresa_id, activo)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_abonos_fiado ON abonos_fiado(fiado_id)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_abonos_apartado ON abonos_apartado(apartado_id)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_apartados_empresa ON apartados(empresa_id, estado)'); } catch (_) {}

    await db.execute('''
      CREATE TABLE IF NOT EXISTS apartado_productos (
        id TEXT PRIMARY KEY, apartado_id TEXT NOT NULL,
        empresa_id TEXT NOT NULL,
        producto_id TEXT,
        nombre TEXT NOT NULL,
        cantidad REAL NOT NULL DEFAULT 1,
        precio REAL NOT NULL DEFAULT 0,
        costo REAL,
        entregado INTEGER DEFAULT 0,
        fecha_entrega TEXT,
        synced INTEGER DEFAULT 0
      )
    ''');
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_apartado_prods ON apartado_productos(apartado_id)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_cierres_empresa_fecha ON cierres_dia(empresa_id, fecha)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_synced ON ventas(synced)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_recordatorios_empresa_fecha ON recordatorios(empresa_id, fecha)'); } catch (_) {}
  }

  // Migraciones por versión — agregar aquí cuando suba dbVersion
  static Future<void> _onUpgrade(Database db, int oldV, int newV) async {
    // Siempre crear índices si no existen — cada uno con try/catch para no bloquear
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_productos_empresa ON productos(empresa_id, activo)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_ventas_empresa_fecha ON ventas(empresa_id, created_at)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_detalle_venta ON detalle_ventas(venta_id)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_gastos_empresa_fecha ON gastos(empresa_id, created_at)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_fiados_empresa ON fiados(empresa_id, estado)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_clientes_empresa ON clientes(empresa_id, activo)'); } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_cierres_empresa_fecha ON cierres_dia(empresa_id, fecha)'); } catch (_) {}
    // IMPORTANTE: bloques en orden ASCENDENTE para migraciones en cadena correctas
    if (oldV < 3) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS cierres_dia (
            id TEXT PRIMARY KEY, empresa_id TEXT NOT NULL,
            fecha TEXT NOT NULL,
            total_ventas REAL DEFAULT 0, cantidad_ventas INTEGER DEFAULT 0,
            total_gastos REAL DEFAULT 0, ganancia REAL DEFAULT 0,
            efectivo_esperado REAL DEFAULT 0, efectivo_contado REAL DEFAULT 0,
            diferencia REAL DEFAULT 0,
            notas TEXT, synced INTEGER DEFAULT 0, created_at TEXT
          )
        ''');
      } catch (_) {}
    }
    if (oldV < 4) {
      try { await db.execute('ALTER TABLE productos ADD COLUMN es_elaborado INTEGER DEFAULT 0'); } catch (_) {}
      try { await db.execute('ALTER TABLE productos ADD COLUMN costo_produccion REAL DEFAULT 0'); } catch (_) {}
      try { await db.execute('ALTER TABLE productos ADD COLUMN unidades_producidas REAL DEFAULT 1'); } catch (_) {}
    }
    if (oldV < 7) {
      try { await db.execute('ALTER TABLE cierres_dia ADD COLUMN ganancia_real REAL DEFAULT 0'); } catch (_) {}
    }
    if (oldV < 8) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS recordatorios (
            id TEXT PRIMARY KEY,
            empresa_id TEXT NOT NULL,
            titulo TEXT NOT NULL,
            cliente_id TEXT,
            cliente_nombre TEXT,
            fecha TEXT NOT NULL,
            hora TEXT,
            completado INTEGER DEFAULT 0,
            created_at TEXT NOT NULL
          )
        ''');
      } catch (_) {}
      try { await db.execute('CREATE INDEX IF NOT EXISTS idx_recordatorios_empresa_fecha ON recordatorios(empresa_id, fecha)'); } catch (_) {}
    }
    if (oldV < 9) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS apartado_productos (
            id TEXT PRIMARY KEY, apartado_id TEXT NOT NULL,
            empresa_id TEXT NOT NULL,
            producto_id TEXT,
            nombre TEXT NOT NULL,
            cantidad REAL NOT NULL DEFAULT 1,
            precio REAL NOT NULL DEFAULT 0,
            costo REAL,
            entregado INTEGER DEFAULT 0,
            fecha_entrega TEXT,
            synced INTEGER DEFAULT 0
          )
        ''');
      } catch (_) {}
      try { await db.execute('CREATE INDEX IF NOT EXISTS idx_apartado_prods ON apartado_productos(apartado_id)'); } catch (_) {}
    }
    if (oldV < 10) {
      try { await db.execute('ALTER TABLE abonos_apartado ADD COLUMN tipo TEXT DEFAULT \'abono\''); } catch (_) {}
    }
    if (oldV < 11) {
      try { await db.execute('ALTER TABLE encargos ADD COLUMN cliente_nombre TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE fiados ADD COLUMN cliente_nombre TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE fiados ADD COLUMN cliente_telefono TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE apartados ADD COLUMN cliente_nombre TEXT'); } catch (_) {}
      try { await db.execute('ALTER TABLE apartados ADD COLUMN cliente_telefono TEXT'); } catch (_) {}
    }
    if (oldV < 12) {
      try { await db.execute('ALTER TABLE encargos ADD COLUMN costo_pedido REAL DEFAULT 0'); } catch (_) {}
    }
    if (oldV < 13) {
      try { await db.execute('ALTER TABLE productos ADD COLUMN precio_oferta REAL'); } catch (_) {}
      try { await db.execute('ALTER TABLE productos ADD COLUMN descuento_porcentaje REAL'); } catch (_) {}
    }
    if (oldV < 14) {
      // Guardar costo unitario en detalle_ventas para calcular ganancias
      // sin depender de que la tabla productos esté cargada en SQLite.
      try { await db.execute('ALTER TABLE detalle_ventas ADD COLUMN precio_compra REAL DEFAULT 0'); } catch (_) {}
    }
    if (oldV < 15) {
      // Agregar synced a recordatorios para habilitar sync multi-dispositivo.
      try { await db.execute('ALTER TABLE recordatorios ADD COLUMN synced INTEGER DEFAULT 0'); } catch (_) {}
    }
    if (oldV < 18) {
      try { await db.execute("ALTER TABLE fiados ADD COLUMN detalle TEXT"); } catch (_) {}
    }
    if (oldV < 17) {
      try { await db.execute('ALTER TABLE encargos ADD COLUMN categoria TEXT'); } catch (_) {}
    }
    if (oldV < 16) {
      // Carta Digital: disponibilidad diaria por producto y toggle de carta activa.
      try { await db.execute('ALTER TABLE productos ADD COLUMN carta_disponible INTEGER DEFAULT 1'); } catch (_) {}
      try { await db.execute('ALTER TABLE vitrina_config ADD COLUMN carta_activa INTEGER DEFAULT 0'); } catch (_) {}
    }
  }


  // ============================================================
  // HELPERS GENÉRICOS
  // ============================================================

  static Future<int> insertar(String tabla, Map<String, dynamic> data) async {
    final db = await database;
    return db.insert(tabla, data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<int> actualizar(String tabla, Map<String, dynamic> data,
      String whereCol, String whereVal) async {
    final db = await database;
    return db.update(tabla, data,
        where: '$whereCol = ?', whereArgs: [whereVal]);
  }

  static Future<int> eliminar(
      String tabla, String whereCol, String whereVal) async {
    final db = await database;
    return db.delete(tabla, where: '$whereCol = ?', whereArgs: [whereVal]);
  }

  static Future<List<Map<String, dynamic>>> consultar(
      String tabla, String empresaId,
      {String? orderBy}) async {
    final db = await database;
    return db.query(tabla,
        where: 'empresa_id = ?',
        whereArgs: [empresaId],
        orderBy: orderBy ?? 'created_at DESC');
  }

  static Future<List<Map<String, dynamic>>> consultarPendientesSync(
      String tabla) async {
    final db = await database;
    return db.query(tabla, where: 'synced = ?', whereArgs: [0]);
  }

  static Future<void> marcarSynced(String tabla, String id) async {
    final db = await database;
    await db.update(tabla, {'synced': 1}, where: 'id = ?', whereArgs: [id]);
  }

  /// Rellena precio_compra en detalle_ventas locales usando la tabla productos.
  /// Llama esto después de cachear detalles desde Supabase para que la ganancia
  /// se calcule correctamente en cualquier dispositivo.
  static Future<void> backfillPrecioCompra() async {
    final db = await database;
    try {
      await db.rawUpdate('''
        UPDATE detalle_ventas
        SET precio_compra = (
          SELECT COALESCE(p.precio_compra, 0)
          FROM productos p
          WHERE p.id = detalle_ventas.producto_id
            AND p.precio_compra > 0
        )
        WHERE (precio_compra IS NULL OR precio_compra = 0)
          AND producto_id IS NOT NULL
          AND EXISTS (
            SELECT 1 FROM productos p
            WHERE p.id = detalle_ventas.producto_id
              AND p.precio_compra > 0
          )
      ''');
    } catch (_) {}
  }

  static Future<void> cerrar() async {
    final db = await database;
    await db.close();
    _db = null;
  }

  /// Limpia todos los datos locales al cerrar sesión o cambiar de cuenta.
  /// Preserva la estructura de la BD pero borra todos los registros.
  static Future<void> limpiarDatosLocales() async {
    final db = await database;
    const tablas = [
      'empresas', 'categorias', 'productos', 'clientes', 'ventas',
      'detalle_ventas', 'fiados', 'abonos_fiado', 'apartados',
      'abonos_apartado', 'apartado_productos', 'gastos', 'encargos',
      'movimientos_puntos', 'cierres_dia', 'recordatorios',
    ];
    for (final tabla in tablas) {
      try { await db.delete(tabla); } catch (_) {}
    }
  }
}
