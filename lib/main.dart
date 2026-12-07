
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  runApp(const TokoKuApp());
}

const blue = Color(0xFF1769AA);
const bg = Color(0xFFF4F7FB);

const categories = [
  'Sembako',
  'Makanan',
  'Bahan Makanan',
  'Minuman',
];

String rupiah(int value) {
  final formatted = value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]}.',
  );
  return 'Rp $formatted';
}

// =====================================================
// MODEL PRODUK
// =====================================================

class Product {
  final int? id;
  final String name;
  final String category;
  final int price;
  final int stock;
  final String? imagePath;

  const Product({
    this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.stock,
    this.imagePath,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'stock': stock,
        'image_path': imagePath,
      };

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as int,
      name: map['name'] as String,
      category: map['category'] as String,
      price: map['price'] as int,
      stock: map['stock'] as int,
      imagePath: map['image_path'] as String?,
    );
  }
}

// =====================================================
// DATABASE
// =====================================================

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;

    final dbPath = p.join(
      await getDatabasesPath(),
      'tokoku.db',
    );

    _db = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            price INTEGER NOT NULL,
            stock INTEGER NOT NULL,
            image_path TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE sales(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            total INTEGER NOT NULL,
            payment INTEGER NOT NULL,
            change_amount INTEGER NOT NULL,
            date TEXT NOT NULL,
            items TEXT NOT NULL
          )
        ''');

        await db.insert('products', {
          'name': 'Beras 5 Kg',
          'category': 'Sembako',
          'price': 75000,
          'stock': 20,
        });

        await db.insert('products', {
          'name': 'Minyak Goreng 1 L',
          'category': 'Sembako',
          'price': 18000,
          'stock': 30,
        });

        await db.insert('products', {
          'name': 'Gula Pasir 1 Kg',
          'category': 'Sembako',
          'price': 17000,
          'stock': 25,
        });

        await db.insert('products', {
          'name': 'Telur 1 Kg',
          'category': 'Bahan Makanan',
          'price': 29000,
          'stock': 15,
        });
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE products ADD COLUMN image_path TEXT',
          );
        }
      },
    );

    return _db!;
  }

  Future<List<Product>> getProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'name ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<void> saveProduct(Product product) async {
    final db = await database;
    final data = product.toMap()..remove('id');

    if (product.id == null) {
      await db.insert('products', data);
    } else {
      await db.update(
        'products',
        data,
        where: 'id = ?',
        whereArgs: [product.id],
      );
    }
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> getSales() async {
    final db = await database;
    return db.query('sales', orderBy: 'id DESC');
  }

  Future<void> checkout(
    List<Product> products,
    Map<int, int> cart,
    int total,
    int payment,
  ) async {
    final db = await database;

    if (cart.isEmpty) {
      throw Exception('Keranjang masih kosong');
    }

    if (payment < total) {
      throw Exception('Pembayaran tidak mencukupi');
    }

    await db.transaction((txn) async {
      final details = <String>[];

      for (final entry in cart.entries) {
        final matching = products.where(
          (item) => item.id == entry.key,
        );

        if (matching.isEmpty) {
          throw Exception('Produk tidak ditemukan');
        }

        final product = matching.first;

        final rows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [product.id],
          limit: 1,
        );

        if (rows.isEmpty) {
          throw Exception('Produk ${product.name} tidak ditemukan');
        }

        final stock = rows.first['stock'] as int;

        if (stock < entry.value) {
          throw Exception('Stok ${product.name} tidak mencukupi');
        }

        await txn.update(
          'products',
          {'stock': stock - entry.value},
          where: 'id = ?',
          whereArgs: [product.id],
        );

        details.add('${product.name} x${entry.value}');
      }

      await txn.insert('sales', {
        'total': total,
        'payment': payment,
        'change_amount': payment - total,
        'date': DateTime.now().toIso8601String(),
        'items': details.join(', '),
      });
    });
  }
}

// =====================================================
// WIDGET FOTO PRODUK
// =====================================================

Widget productImage(
  String? imagePath, {
  double size = 65,
}) {
  if (imagePath != null &&
      imagePath.isNotEmpty &&
      File(imagePath).existsSync()) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.file(
        File(imagePath),
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }

  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFFE4F0FC),
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Icon(
      Icons.inventory_2,
      color: blue,
      size: 32,
    ),
  );
}

// =====================================================
// APLIKASI
// =====================================================

class TokoKuApp extends StatelessWidget {
  const TokoKuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TokoKu',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: blue),
        scaffoldBackgroundColor: bg,
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 0,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const LoginPage(),
    );
  }
}

// =====================================================
// LOGIN
// =====================================================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final username = TextEditingController();
  final password = TextEditingController();

  void login() {
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi username dan password terlebih dahulu'),
        ),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const MainPage()),
    );
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const CircleAvatar(
                radius: 48,
                backgroundColor: blue,
                child: Icon(
                  Icons.storefront,
                  color: Colors.white,
                  size: 48,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'TokoKu',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text('Aplikasi Kasir Toko Sembako'),
              const SizedBox(height: 35),
              TextField(
                controller: username,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock),
                ),
                onSubmitted: (_) => login(),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  onPressed: login,
                  child: const Text('LOGIN'),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Demo: isi username dan password bebas',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// HALAMAN UTAMA
// =====================================================

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int tab = 0;
  final Map<int, int> cart = {};

  String search = '';
  String category = 'Semua';

  late Future<List<Product>> productsFuture;
  late Future<List<Map<String, Object?>>> salesFuture;

  @override
  void initState() {
    super.initState();
    loadData();
  }

  void loadData() {
    productsFuture = AppDatabase.instance.getProducts();
    salesFuture = AppDatabase.instance.getSales();
  }

  Future<void> refresh() async {
    if (!mounted) return;

    setState(loadData);
    await productsFuture;
  }

  int get cartCount =>
      cart.values.fold(0, (previous, value) => previous + value);

  int total(List<Product> products) {
    int sum = 0;

    for (final entry in cart.entries) {
      for (final product in products) {
        if (product.id == entry.key) {
          sum += product.price * entry.value;
        }
      }
    }

    return sum;
  }

  void addCart(Product product) {
    final quantity = cart[product.id] ?? 0;

    if (quantity >= product.stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Jumlah melebihi stok tersedia'),
        ),
      );
      return;
    }

    setState(() {
      cart[product.id!] = quantity + 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      homePage(),
      productsPage(),
      transactionPage(),
      profilePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TokoKu',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (tab == 0)
            IconButton(
              onPressed: () => setState(() => tab = 2),
              icon: Badge(
                label: Text('$cartCount'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
        ],
      ),
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) {
          setState(() => tab = value);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Produk',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Transaksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  // ===================================================
  // BERANDA
  // ===================================================

  Widget homePage() {
    return FutureBuilder<List<Product>>(
      future: productsFuture,
      builder: (context, snapshot) {
        final products = snapshot.data ?? [];

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(child: Text('Gagal memuat produk'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: blue,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selamat Datang di TokoKu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Belanja kebutuhan harian lebih mudah.',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Produk Pilihan',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            ...products.take(4).map(productTile),
            TextButton(
              onPressed: () => setState(() => tab = 1),
              child: const Text('Lihat semua produk'),
            ),
          ],
        );
      },
    );
  }

  // ===================================================
  // DAFTAR PRODUK
  // ===================================================

  Widget productsPage() {
    return FutureBuilder<List<Product>>(
      future: productsFuture,
      builder: (context, snapshot) {
        final allProducts = snapshot.data ?? [];

        final filtered = allProducts.where((product) {
          final matchName = product.name
              .toLowerCase()
              .contains(search.toLowerCase());

          final matchCategory =
              category == 'Semua' || product.category == category;

          return matchName && matchCategory;
        }).toList();

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(child: Text('Gagal memuat produk'));
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                onChanged: (value) {
                  setState(() => search = value);
                },
                decoration: const InputDecoration(
                  hintText: 'Cari nama produk...',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  'Semua',
                  ...categories,
                ].map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(item),
                      selected: category == item,
                      onSelected: (_) {
                        setState(() => category = item);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('Produk tidak ditemukan'))
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: filtered.map(productTile).toList(),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => productForm(),
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Produk'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ===================================================
  // KARTU PRODUK
  // ===================================================

  Widget productTile(Product product) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: productImage(product.imagePath),
        title: Text(
          product.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${product.category} • Stok: ${product.stock}\n'
          '${rupiah(product.price)}',
        ),
        isThreeLine: true,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DetailPage(
                product: product,
                onAdd: () {
                  addCart(product);
                  Navigator.pop(context);
                },
              ),
            ),
          );
        },
        trailing: tab == 1
            ? PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') {
                    await productForm(product: product);
                  } else if (value == 'delete') {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Hapus produk?'),
                        content: Text(
                          'Yakin ingin menghapus ${product.name}?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('Batal'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, true),
                            child: const Text('Hapus'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true && mounted) {
                      await AppDatabase.instance.deleteProduct(
                        product.id!,
                      );
                      await refresh();
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Hapus'),
                  ),
                ],
              )
            : IconButton(
                onPressed: () => addCart(product),
                icon: const Icon(
                  Icons.add_shopping_cart,
                  color: blue,
                ),
              ),
      ),
    );
  }

  // ===================================================
  // FORM TAMBAH DAN EDIT PRODUK
  // ===================================================

  Future<void> productForm({Product? product}) async {
    final nameController = TextEditingController(
      text: product?.name ?? '',
    );

    final priceController = TextEditingController(
      text: product == null ? '' : '${product.price}',
    );

    final stockController = TextEditingController(
      text: product == null ? '' : '${product.stock}',
    );

    String selectedCategory = categories.contains(product?.category)
        ? product!.category
        : 'Sembako';

    String? selectedImagePath = product?.imagePath;

    try {
      final result = await showDialog<Map<String, Object?>>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              return AlertDialog(
                title: Text(
                  product == null ? 'Tambah Produk' : 'Edit Produk',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          try {
                            final picker = ImagePicker();
                            final image = await picker.pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 75,
                              maxWidth: 1000,
                            );

                            if (image != null &&
                                dialogContext.mounted) {
                              setDialogState(() {
                                selectedImagePath = image.path;
                              });
                            }
                          } catch (error) {
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext)
                                  .showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Gagal memilih foto: $error',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        child: Column(
                          children: [
                            productImage(
                              selectedImagePath,
                              size: 110,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Pilih Foto Produk',
                              style: TextStyle(
                                color: blue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama produk',
                          prefixIcon: Icon(Icons.inventory_2),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: priceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga',
                          prefixText: 'Rp ',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: stockController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Stok',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedCategory,
                        decoration: const InputDecoration(
                          labelText: 'Kategori',
                        ),
                        items: categories.map((item) {
                          return DropdownMenuItem(
                            value: item,
                            child: Text(item),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setDialogState(() {
                            selectedCategory = value ?? 'Sembako';
                          });
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final productName = nameController.text.trim();
                      final price = int.tryParse(
                        priceController.text.trim(),
                      );
                      final stock = int.tryParse(
                        stockController.text.trim(),
                      );

                      if (productName.isEmpty ||
                          price == null ||
                          stock == null ||
                          price <= 0 ||
                          stock < 0) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Isi nama, harga, dan stok dengan benar.',
                            ),
                          ),
                        );
                        return;
                      }

                      Navigator.pop(dialogContext, {
                        'name': productName,
                        'price': price,
                        'stock': stock,
                        'category': selectedCategory,
                        'image': selectedImagePath,
                      });
                    },
                    child: const Text('Simpan'),
                  ),
                ],
              );
            },
          );
        },
      );

      if (result == null || !mounted) return;

      String? savedImagePath = result['image'] as String?;

      // Simpan foto ke folder permanen aplikasi.
      if (savedImagePath != null &&
          savedImagePath != product?.imagePath) {
        final directory = await getApplicationDocumentsDirectory();
        final imageDirectory = Directory(
          p.join(directory.path, 'product_images'),
        );

        if (!await imageDirectory.exists()) {
          await imageDirectory.create(recursive: true);
        }

        final extension = p.extension(savedImagePath);
        final fileName =
            'produk_${DateTime.now().microsecondsSinceEpoch}$extension';

        final destination = p.join(imageDirectory.path, fileName);

        await File(savedImagePath).copy(destination);
        savedImagePath = destination;
      }

      await AppDatabase.instance.saveProduct(
        Product(
          id: product?.id,
          name: result['name'] as String,
          category: result['category'] as String,
          price: result['price'] as int,
          stock: result['stock'] as int,
          imagePath: savedImagePath,
        ),
      );

      await refresh();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            product == null
                ? 'Produk berhasil ditambahkan'
                : 'Produk berhasil diperbarui',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan produk: $error')),
      );
    } finally {
      nameController.dispose();
      priceController.dispose();
      stockController.dispose();
    }
  }

  // ===================================================
  // TRANSAKSI DAN KERANJANG
  // ===================================================

  Widget transactionPage() {
    return FutureBuilder<List<Product>>(
      future: productsFuture,
      builder: (context, snapshot) {
        final products = snapshot.data ?? [];

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(child: Text('Gagal memuat keranjang'));
        }

        final selectedProducts = products
            .where((product) => cart.containsKey(product.id))
            .toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Keranjang Belanja',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            if (selectedProducts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: Text('Keranjang masih kosong')),
              ),
            ...selectedProducts.map((product) {
              final quantity = cart[product.id] ?? 0;

              return Card(
                child: ListTile(
                  leading: productImage(
                    product.imagePath,
                    size: 50,
                  ),
                  title: Text(product.name),
                  subtitle: Text(
                    '$quantity x ${rupiah(product.price)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () {
                          setState(() {
                            final qty = cart[product.id] ?? 0;

                            if (qty <= 1) {
                              cart.remove(product.id);
                            } else {
                              cart[product.id!] = qty - 1;
                            }
                          });
                        },
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('$quantity'),
                      IconButton(
                        onPressed: () => addCart(product),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const Divider(height: 30),
            Text(
              'Total: ${rupiah(total(products))}',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: selectedProducts.isEmpty
                    ? null
                    : () => pay(products),
                icon: const Icon(Icons.payment),
                label: const Text('Checkout / Bayar'),
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              'Riwayat Penjualan',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            FutureBuilder<List<Map<String, Object?>>>(
              future: salesFuture,
              builder: (context, salesSnapshot) {
                if (salesSnapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (salesSnapshot.hasError) {
                  return const Text('Gagal memuat riwayat penjualan');
                }

                final sales = salesSnapshot.data ?? [];

                if (sales.isEmpty) {
                  return const Text('Belum ada transaksi');
                }

                return Column(
                  children: sales.map((sale) {
                    final saleTotal = sale['total'] as int;
                    final saleDate = sale['date'] as String;
                    final saleItems = sale['items'] as String;

                    return Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.receipt_long,
                          color: blue,
                        ),
                        title: Text(rupiah(saleTotal)),
                        subtitle: Text('$saleDate\n$saleItems'),
                        isThreeLine: true,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }

  // ===================================================
  // PEMBAYARAN
  // ===================================================

  Future<void> pay(List<Product> products) async {
    final amountController = TextEditingController();
    final sum = total(products);

    try {
      final paid = await showDialog<int>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Pembayaran'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Total belanja: ${rupiah(sum)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Uang pembayaran',
                    prefixText: 'Rp ',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () {
                  final payment = int.tryParse(
                    amountController.text.trim(),
                  );

                  if (payment == null || payment < sum) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Uang pembayaran kurang atau tidak valid',
                        ),
                      ),
                    );
                    return;
                  }

                  Navigator.pop(dialogContext, payment);
                },
                child: const Text('Lanjutkan'),
              ),
            ],
          );
        },
      );

      if (paid == null || !mounted) return;

      await AppDatabase.instance.checkout(
        products,
        Map<int, int>.from(cart),
        sum,
        paid,
      );

      if (!mounted) return;

      setState(() {
        cart.clear();
        loadData();
      });

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Transaksi Berhasil'),
          content: Text(
            'Total: ${rupiah(sum)}\n'
            'Bayar: ${rupiah(paid)}\n'
            'Kembalian: ${rupiah(paid - sum)}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );

      await refresh();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Transaksi gagal: $error')),
      );
    } finally {
      amountController.dispose();
    }
  }

  // ===================================================
  // PROFIL
  // ===================================================

  Widget profilePage() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 20),
        const CircleAvatar(
          radius: 48,
          backgroundColor: blue,
          child: Icon(
            Icons.person,
            color: Colors.white,
            size: 52,
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'Admin TokoKu',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Center(child: Text('Administrator')),
        const SizedBox(height: 25),
        const Card(
          child: ListTile(
            leading: Icon(Icons.store, color: blue),
            title: Text('TokoKu'),
            subtitle: Text('Aplikasi Kasir Toko Sembako'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.storage, color: blue),
            title: Text('Database'),
            subtitle: Text('SQLite - Penyimpanan Lokal'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline, color: blue),
            title: Text('Tentang Aplikasi'),
            subtitle: Text('TokoKu versi 1.1'),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => const LoginPage(),
              ),
            );
          },
          icon: const Icon(Icons.logout),
          label: const Text('Keluar'),
        ),
      ],
    );
  }
}

// =====================================================
// DETAIL PRODUK
// =====================================================

class DetailPage extends StatelessWidget {
  final Product product;
  final VoidCallback onAdd;

  const DetailPage({
    super.key,
    required this.product,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Produk')),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: productImage(
                product.imagePath,
                size: 180,
              ),
            ),
            const SizedBox(height: 25),
            Text(
              product.name,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text('Kategori: ${product.category}'),
            Text('Harga: ${rupiah(product.price)}'),
            Text('Stok tersedia: ${product.stock}'),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: product.stock > 0 ? onAdd : null,
                icon: const Icon(Icons.add_shopping_cart),
                label: const Text('Tambah ke Keranjang'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
