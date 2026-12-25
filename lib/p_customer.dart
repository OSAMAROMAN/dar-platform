part of 'main.dart';

// ====================================================================
//  تطبيق العميل داخل التطبيق: القائمة والطلب والتتبّع والحساب
// ====================================================================

class ShopStore extends ChangeNotifier {
  Map<String, dynamic>? menu;
  bool loading = false;
  String? error;
  final Map<int, double> cart = {};
  final Map<int, String> itemNotes = {};
  final Map<String, Uint8List?> imgs = {};
  final Set<String> _imgBusy = {};
  List<Map<String, dynamic>> orders = [];
  bool ordersLoaded = false;
  Map<String, dynamic> profile = {};
  List<Map<String, dynamic>> _local = [];
  String? _uidLoaded;

  List<Map<String, dynamic>> get items => asMapList(menu?['items']);
  bool get isOpen => menu?['open'] != false;
  double get fee => _d(menu?['deliveryFee']);
  double get minOrder => _d(menu?['minOrder']);
  List<Map<String, dynamic>> get payments {
    final l = asMapList(menu?['payments']);
    return l.isEmpty ? [{'id': 'cod', 'title': 'الدفع عند الاستلام', 'kind': 'cod', 'info': '', 'needRef': false}] : l;
  }

  Map<String, dynamic>? itemById(int id) {
    for (final i in items) {
      if (_d(i['id']).toInt() == id) return i;
    }
    return null;
  }

  double step(Map<String, dynamic> it) => '${it['unit'] ?? 'piece'}' == 'piece' ? 1 : 100;
  double qtyOf(int id) => cart[id] ?? 0;
  double lineTotal(Map<String, dynamic> it, double q) => _d(it['price']) * q * unitFactor('${it['unit'] ?? 'piece'}');

  List<(Map<String, dynamic>, double)> get lines {
    final out = <(Map<String, dynamic>, double)>[];
    for (final e in cart.entries) {
      final it = itemById(e.key);
      if (it != null && e.value > 0) out.add((it, e.value));
    }
    return out;
  }

  double get subtotal => lines.fold<double>(0, (a, l) => a + lineTotal(l.$1, l.$2));
  int get cartCount => lines.length;

  void change(Map<String, dynamic> it, int dir) {
    final id = _d(it['id']).toInt();
    final nx = max(0.0, qtyOf(id) + dir * step(it));
    if (nx > 0) {
      cart[id] = nx;
    } else {
      cart.remove(id);
      itemNotes.remove(id);
    }
    notifyListeners();
  }

  void setNote(int id, String t) {
    if (t.trim().isEmpty) {
      itemNotes.remove(id);
    } else {
      itemNotes[id] = t.trim();
    }
    notifyListeners();
  }

  /// يعيد أصناف طلب سابق إلى السلة (المتوفر منها فقط) ويعيد عددها
  int reorder(List<Map<String, dynamic>> lines) {
    cart.clear();
    itemNotes.clear();
    var n = 0;
    for (final l in lines) {
      final id = _d(l['pid']).toInt();
      final it = itemById(id);
      if (it == null || it['av'] == false) continue;
      cart[id] = _d(l['qty']);
      n++;
    }
    notifyListeners();
    return n;
  }

  void clearCart() {
    cart.clear();
    itemNotes.clear();
    notifyListeners();
  }

  Future<File?> _file() async {
    final u = cloud.uid;
    if (u == null) return null;
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/customer_orders_$u.json');
  }

  Future<void> init() async {
    if (_uidLoaded == cloud.uid) return;
    _uidLoaded = cloud.uid;
    _local = [];
    orders = [];
    cart.clear();
    try {
      final f = await _file();
      if (f != null && await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is List) _local = [for (final e in j) if (e is Map) Map<String, dynamic>.from(e)];
      }
    } catch (_) {}
  }

  Future<void> wipeLocal() async {
    try {
      final f = await _file();
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
    _local = [];
    orders = [];
    cart.clear();
    profile = {};
  }

  Future<void> _saveLocal() async {
    try {
      final f = await _file();
      if (f != null) await f.writeAsString(jsonEncode(_local.take(60).toList()));
    } catch (_) {}
  }

  Future<Directory> _cacheDir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/imgcache');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// يعرض آخر قائمة محفوظة فوراً (حتى بلا إنترنت) ثم يحدّثها
  Future<void> loadMenu() async {
    if (menu == null) {
      try {
        final f = File('${(await getApplicationDocumentsDirectory()).path}/menu_cache_$kTenantId.json');
        if (await f.exists()) {
          final j = jsonDecode(await f.readAsString());
          if (j is Map && j['enabled'] != false) {
            menu = Map<String, dynamic>.from(j);
            notifyListeners();
          }
        }
      } catch (_) {}
    }
    loading = menu == null;
    error = null;
    notifyListeners();
    final m = await cloud.getMenu();
    loading = false;
    if (m == null) {
      if (menu == null) error = 'تعذّر تحميل القائمة. تحقق من الاتصال.';
    } else if (m.isEmpty || m['enabled'] == false) {
      menu = null;
      error = 'القائمة غير متاحة حالياً.';
    } else {
      menu = m;
      try {
        await File('${(await getApplicationDocumentsDirectory()).path}/menu_cache_$kTenantId.json').writeAsString(jsonEncode(m));
      } catch (_) {}
    }
    notifyListeners();
  }

  /// تحميل صورة صنف: من الذاكرة، ثم من التخزين المحلي، وإلا من السحابة مرة واحدة فقط لكل إصدار
  Future<void> ensureImg(String id, {String ver = ''}) async {
    if (imgs.containsKey(id) || _imgBusy.contains(id)) return;
    _imgBusy.add(id);
    try {
      final safe = ver.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final dir = await _cacheDir();
      final f = File('${dir.path}/${kTenantId}_${id}_$safe.img');
      if (safe.isNotEmpty && await f.exists()) {
        imgs[id] = await f.readAsBytes();
      } else {
        final d = await cloud.getMenuImg(id);
        final b = d == null ? null : _decodeImg(d);
        imgs[id] = b;
        if (b != null && safe.isNotEmpty) {
          for (final e in dir.listSync()) {
            final nm = e.path.split('/').last;
            if (e is File && nm.startsWith('${kTenantId}_${id}_') && e.path != f.path) {
              try {
                e.deleteSync();
              } catch (_) {}
            }
          }
          await f.writeAsBytes(b);
        }
      }
    } catch (_) {}
    _imgBusy.remove(id);
    notifyListeners();
  }

  bool _cpSynced = false;

  Future<void> loadProfile() async {
    final p = await cloud.getProfile();
    if (p != null) {
      profile = p;
      notifyListeners();
      // يضمن ظهور العميل في ملف عملاء المالك حتى لو سجّل قبل هذه الميزة
      if (!_cpSynced && '${p['phone'] ?? ''}'.isNotEmpty) {
        _cpSynced = true;
        cloud.patchCustProfile({
          'name': '${p['name'] ?? ''}'.isEmpty ? '${p['phone']}' : '${p['name']}',
          'phone': '${p['phone']}',
          if ('${p['address'] ?? ''}'.isNotEmpty) 'address': p['address'],
          if (p['lat'] is num && p['lng'] is num) ...{'lat': p['lat'], 'lng': p['lng']},
        });
      }
    }
  }

  Future<bool> saveProfile(Map<String, dynamic> p) async {
    final ok = await cloud.saveProfile(p);
    if (ok) {
      profile = {...profile, ...p};
      notifyListeners();
      // يصل المالك عنوانك وموقعك المحدّثان في ملف عملائه
      final cp = <String, dynamic>{
        'name': '${profile['name'] ?? ''}',
        'phone': '${profile['phone'] ?? ''}',
        if ('${profile['address'] ?? ''}'.isNotEmpty) 'address': profile['address'],
        if (profile['lat'] is num && profile['lng'] is num) ...{'lat': profile['lat'], 'lng': profile['lng']},
      };
      if ('${cp['phone']}'.isNotEmpty) cloud.patchCustProfile(cp);
    }
    return ok;
  }

  Future<String?> submit({
    required String name,
    required String phone,
    required String address,
    required String notes,
    required Map<String, dynamic> pay,
    required String ref,
    required String receipt,
    String coupon = '',
    LatLng? loc,
  }) async {
    if (!isOpen) return 'المتجر لا يستقبل الطلبات حالياً';
    final ls = lines;
    if (ls.isEmpty) return 'السلة فارغة';
    final sub = subtotal;
    if (minOrder > 0 && sub < minOrder) return 'الحد الأدنى للطلب ${money(minOrder)}';
    final key = 'w${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${_rnd(6)}';
    final body = <String, dynamic>{
      'uid': cloud.uid,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'status': 'pending',
      'customer': {
        'name': name,
        'phone': phone,
        'address': address,
        'notes': notes,
        if (loc != null) 'lat': loc.lat,
        if (loc != null) 'lng': loc.lng,
      },
      'items': [
        for (final l in ls) {'pid': _d(l.$1['id']).toInt(), 'qty': l.$2, 'name': '${l.$1['name']}', 'price': _d(l.$1['price']), 'unit': '${l.$1['unit'] ?? 'piece'}', if ((itemNotes[_d(l.$1['id']).toInt()] ?? '').isNotEmpty) 'note': itemNotes[_d(l.$1['id']).toInt()]}
      ],
      'payment': {
        'id': '${pay['id']}',
        'title': '${pay['title']}',
        'kind': '${pay['kind'] ?? 'cod'}',
        'ref': pay['kind'] == 'cod' ? '' : ref,
        if (pay['kind'] != 'cod' && receipt.isNotEmpty) 'receipt': receipt,
      },
      'est': sub + fee,
      'delivery': fee,
      if (coupon.trim().isNotEmpty) 'coupon': coupon.trim().toUpperCase(),
    };
    final ok = await cloud.submitCustomerOrder(key, body);
    if (!ok) return 'تعذّر إرسال الطلب. تحقق من الاتصال، أو قد يكون المتجر لا يستقبل الطلبات أو حسابك مقيّداً';
    _local.insert(0, {
      'key': key,
      'lines': [for (final l in ls) {'pid': _d(l.$1['id']).toInt(), 'qty': l.$2}],
      'created': body['createdAt'],
      'total': sub + fee,
      'items': ls.map((l) => '${l.$1['name']}${(itemNotes[_d(l.$1['id']).toInt()] ?? '').isEmpty ? '' : ' (${itemNotes[_d(l.$1['id']).toInt()]})'} × ${qtyLabelOf(l.$1, l.$2)}').join('، '),
    });
    await _saveLocal();
    cart.clear();
    itemNotes.clear();
    notifyListeners();
    refreshOrders();
    return null;
  }

  String qtyLabelOf(Map<String, dynamic> it, double q) {
    final u = '${it['unit'] ?? 'piece'}';
    return u == 'piece' ? qtyText(q) : '${qtyText(q)} ${u == 'g100' ? 'جم' : 'مل'}';
  }

  Future<void> refreshOrders() async {
    if (cloud.uid == null) return;
    final merged = <String, Map<String, dynamic>>{};
    final cl = await cloud.myOrdersCloud();
    if (cl != null) {
      cl.forEach((k, v) {
        if (v is Map) merged[k] = {...Map<String, dynamic>.from(v), 'key': k, 'created': '${v['at'] ?? ''}'};
      });
    }
    for (final l in _local) {
      merged.putIfAbsent('${l['key']}', () => {...l, 'status': 'pending'});
    }
    var n = 0;
    for (final e in merged.entries) {
      final st = '${e.value['status']}';
      if (st == 'done' || st == 'rejected' || st == 'cancelled' || n >= 12) continue;
      n++;
      final t = await cloud.getTrack(e.key);
      if (t != null && t.isNotEmpty) e.value.addAll(t);
    }
    final list = merged.values.toList()..sort((a, b) => '${b['created'] ?? ''}'.compareTo('${a['created'] ?? ''}'));
    orders = list;
    ordersLoaded = true;
    notifyListeners();
  }
}

final ShopStore shop = ShopStore();

String _statusText(String s) => switch (s) {
      'pending' => 'بانتظار قبول المتجر',
      'accepted' => 'تم قبول طلبك ✓',
      'preparing' => 'قيد التحضير',
      'delivering' => 'الكابتن في الطريق إليك',
      'done' => 'تم التسليم',
      'rejected' => 'تعذّر قبول الطلب',
      'cancelled' => 'تم إلغاء الطلب',
      _ => 'جاري التحديث',
    };

Color _statusCol(String s) => switch (s) {
      'pending' => C.orange,
      'accepted' || 'preparing' => C.blue,
      'delivering' => C.purple,
      'done' => C.g2,
      _ => C.red,
    };

// ---------------- الواجهة الرئيسية للعميل ----------------

class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});
  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int tab = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    shop.init().then((_) {
      shop.loadMenu();
      shop.loadProfile();
      shop.refreshOrders();
    });
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (tab == 2 || shop.orders.any((o) => !['done', 'rejected', 'cancelled'].contains('${o['status']}'))) shop.refreshOrders();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final active = shop.orders.where((o) => !['done', 'rejected', 'cancelled'].contains('${o['status']}')).length;
        final titles = ['القائمة', 'السلة', 'طلباتي', 'حسابي'];
        return Scaffold(
          appBar: AppBar(
            flexibleSpace: Container(decoration: BoxDecoration(gradient: C.brandGradient)),
            titleSpacing: 12,
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${shop.menu?['store'] ?? cloud.tenant?['name'] ?? kBrandName}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              Text(titles[tab], style: TextStyle(fontSize: 10, color: C.gold, fontWeight: FontWeight.w700)),
            ]),
            actions: [
              IconButton(
                  onPressed: () {
                    shop.loadMenu();
                    shop.refreshOrders();
                  },
                  icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          body: switch (tab) { 0 => _MenuTab(onCart: () => setState(() => tab = 1)), 1 => _CartTab(onSent: () => setState(() => tab = 2)), 2 => _OrdersTab(onReorder: () => setState(() => tab = 1)), _ => const _ProfileTab() },
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) {
              setState(() => tab = i);
              if (i == 2) shop.refreshOrders();
            },
            destinations: [
              const NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu_rounded), label: 'القائمة'),
              NavigationDestination(
                icon: Badge(label: Text('${shop.cartCount}'), isLabelVisible: shop.cartCount > 0, child: const Icon(Icons.shopping_cart_outlined)),
                selectedIcon: Badge(label: Text('${shop.cartCount}'), isLabelVisible: shop.cartCount > 0, child: const Icon(Icons.shopping_cart_rounded)),
                label: 'السلة',
              ),
              NavigationDestination(
                icon: Badge(label: Text('$active'), isLabelVisible: active > 0, child: const Icon(Icons.receipt_long_outlined)),
                selectedIcon: Badge(label: Text('$active'), isLabelVisible: active > 0, child: const Icon(Icons.receipt_long_rounded)),
                label: 'طلباتي',
              ),
              const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person_rounded), label: 'حسابي'),
            ],
          ),
        );
      },
    );
  }
}

// ---------------- تبويب القائمة ----------------

Widget _thumb(int id, double size, {double radius = 14}) {
  final img = shop.imgs['p$id'];
  return ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Container(
      width: size,
      height: size,
      color: C.tint,
      child: img != null ? Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true) : Icon(Icons.restaurant_rounded, color: C.g.withOpacity(.6), size: size * .42),
    ),
  );
}

class _MenuTab extends StatefulWidget {
  final VoidCallback onCart;
  const _MenuTab({required this.onCart});
  @override
  State<_MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<_MenuTab> {
  String group = '';
  String q = '';

  ({String g, String t}) _split(String n) {
    final i = n.indexOf(' - ');
    return i > 0 ? (g: n.substring(0, i).trim(), t: n.substring(i + 3).trim()) : (g: 'القائمة', t: n);
  }

  Widget _chip(IconData i, String t, {Color? col}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: col ?? C.goldLight),
          const SizedBox(width: 5),
          Text(t, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _header(Map<String, dynamic> m) {
    final logo = shop.imgs['logo'];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: C.brandGradient, borderRadius: BorderRadius.circular(26), border: Border.all(color: C.gold.withOpacity(.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 58,
            height: 58,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: C.gold, width: 2)),
            child: logo != null ? Image.memory(logo, fit: BoxFit.cover) : Icon(Icons.storefront_rounded, color: C.g, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m['store'] ?? ''}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              if ('${m['tagline'] ?? ''}'.isNotEmpty) Text('${m['tagline']}', style: TextStyle(color: C.goldPale, fontSize: 12)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _chip(shop.isOpen ? Icons.check_circle_rounded : Icons.cancel_rounded, shop.isOpen ? 'نستقبل الطلبات' : 'مغلق حالياً', col: shop.isOpen ? const Color(0xFF7CE3A5) : const Color(0xFFFF9C9C)),
          _chip(Icons.delivery_dining_rounded, 'التوصيل ${money(shop.fee)}'),
          if (shop.minOrder > 0) _chip(Icons.shopping_bag_rounded, 'أقل طلب ${money(shop.minOrder)}'),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = shop.menu;
    if (shop.loading && m == null) return const _MenuSkeleton();
    if (m == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Empty(shop.error ?? 'القائمة غير متاحة', icon: Icons.restaurant_menu_rounded),
          FilledButton(onPressed: shop.loadMenu, child: const Text('إعادة المحاولة')),
        ]),
      );
    }
    if (m['logo'] == true) shop.ensureImg('logo', ver: '${m['logoV'] ?? ''}');
    final groups = <String, List<(Map<String, dynamic>, String)>>{};
    for (final it in shop.items.where((i) => q.trim().isEmpty || '${i['name']}'.toLowerCase().contains(q.trim().toLowerCase()))) {
      final s = _split('${it['name']}');
      groups.putIfAbsent(s.g, () => []).add((it, s.t));
    }
    final names = groups.keys.toList();
    final shown = (group.isNotEmpty && groups.containsKey(group)) ? [group] : names;
    return Stack(children: [
      RefreshIndicator(
        onRefresh: shop.loadMenu,
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 14, 0), child: Appear(child: _header(m)))),
          if ('${m['note'] ?? ''}'.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: C.goldTint, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.goldPale)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.campaign_rounded, size: 18, color: C.goldDark),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${m['note']}', style: const TextStyle(fontSize: 12.5, height: 1.6))),
                  ]),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: TextField(onChanged: (v) => setState(() => q = v), decoration: const InputDecoration(hintText: 'ابحث في القائمة...', prefixIcon: Icon(Icons.search_rounded))),
            ),
          ),
          if (names.length > 1)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 54,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(14, 10, 14, 6), children: [
                  for (final g in ['', ...names])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(g.isEmpty ? 'الكل' : g),
                        selected: group == g,
                        selectedColor: C.accent,
                        showCheckmark: false,
                        labelStyle: TextStyle(color: group == g ? Colors.white : C.text, fontWeight: FontWeight.w800, fontSize: 12.5),
                        onSelected: (_) => setState(() => group = g),
                      ),
                    ),
                ]),
              ),
            ),
          if (names.isEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(top: 40), child: Empty('لا توجد أصناف مطابقة', icon: Icons.search_off_rounded))),
          for (final g in shown) ...[
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 0), child: PageHead(g))),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 210, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 268),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => Appear(delay: (i % 6) * 50, child: _ProductCard(item: groups[g]![i].$1, title: groups[g]![i].$2)),
                  childCount: groups[g]!.length,
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ]),
      ),
      Positioned(
        left: 14,
        right: 14,
        bottom: 14,
        child: AnimatedSlide(
          offset: shop.cartCount > 0 ? Offset.zero : const Offset(0, 2),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          child: Pressable(
            child: Material(
              color: C.accent,
              elevation: 6,
              shadowColor: Colors.black45,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: widget.onCart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
                      child: Text('${shop.cartCount}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('عرض السلة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15))),
                    Text(money(shop.subtotal), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(width: 6),
                    const Icon(Icons.shopping_cart_checkout_rounded, color: Colors.white),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _MenuSkeleton extends StatelessWidget {
  const _MenuSkeleton();
  @override
  Widget build(BuildContext context) => ListView(physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.all(14), children: [
        const Skeleton(height: 120, radius: 26),
        const SizedBox(height: 14),
        const Skeleton(height: 48, radius: 14),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: [for (var i = 0; i < 6; i++) const SizedBox(width: 160, child: Skeleton(height: 220, radius: 20))]),
      ]);
}

class _ProductCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final String title;
  const _ProductCard({required this.item, required this.title});
  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  @override
  void initState() {
    super.initState();
    if (widget.item['img'] == true) shop.ensureImg('p${_d(widget.item['id']).toInt()}', ver: '${widget.item['iv'] ?? ''}');
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final id = _d(it['id']).toInt();
    final q = shop.qtyOf(id);
    final av = it['av'] != false;
    final img = shop.imgs['p$id'];
    final u = '${it['unit'] ?? 'piece'}';
    return Pressable(
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => showSheet(context, (_) => _ProductSheet(item: it, title: widget.title)),
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: q > 0 ? C.accent : C.line, width: q > 0 ? 2 : 1)),
            clipBehavior: Clip.antiAlias,
            child: Opacity(
              opacity: av ? 1 : .55,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  flex: 11,
                  child: Stack(fit: StackFit.expand, children: [
                    Container(color: C.tint, child: img != null ? Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true) : Icon(Icons.restaurant_rounded, color: C.g.withOpacity(.5), size: 46)),
                    if (!av)
                      Container(color: Colors.black38, alignment: Alignment.center, child: const Text('غير متوفر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
                    if (av)
                      PositionedDirectional(
                        end: 8,
                        bottom: 8,
                        child: q > 0
                            ? Container(
                                decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(30), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)]),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  InkWell(onTap: () => shop.change(it, -1), borderRadius: BorderRadius.circular(30), child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.remove_rounded, size: 20, color: C.accent))),
                                  Text(shop.qtyLabelOf(it, q), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                  InkWell(onTap: () => shop.change(it, 1), borderRadius: BorderRadius.circular(30), child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.add_rounded, size: 20, color: C.accent))),
                                ]),
                              )
                            : InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  shop.change(it, 1);
                                },
                                borderRadius: BorderRadius.circular(30),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(color: C.accent, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)]),
                                  child: const Icon(Icons.add_rounded, color: Colors.white),
                                ),
                              ),
                      ),
                  ]),
                ),
                Expanded(
                  flex: 7,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.3)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Text(money(_d(it['price'])), style: const TextStyle(color: C.g2, fontWeight: FontWeight.w900, fontSize: 13.5)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(u == 'piece' ? '' : (u == 'g100' ? '/100 جم' : '/100 مل'), style: TextStyle(color: C.muted, fontSize: 10.5))),
                      ]),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductSheet extends StatefulWidget {
  final Map<String, dynamic> item;
  final String title;
  const _ProductSheet({required this.item, required this.title});
  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet> {
  late final int id = _d(widget.item['id']).toInt();
  late final note = TextEditingController(text: shop.itemNotes[id] ?? '');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: shop,
      builder: (context, _) {
        final it = widget.item;
        final q = shop.qtyOf(id);
        final img = shop.imgs['p$id'];
        final av = it['av'] != false;
        final u = '${it['unit'] ?? 'piece'}';
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AspectRatio(aspectRatio: 16 / 10, child: Container(color: C.tint, child: img != null ? Image.memory(img, fit: BoxFit.cover) : Icon(Icons.restaurant_rounded, color: C.g.withOpacity(.5), size: 64))),
          ),
          const SizedBox(height: 14),
          Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Row(children: [
            Text(money(_d(it['price'])), style: const TextStyle(color: C.g2, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(width: 8),
            Badge2(u == 'piece' ? 'للقطعة' : (u == 'g100' ? 'لكل 100 جرام' : 'لكل 100 مل'), C.muted),
          ]),
          const SizedBox(height: 14),
          if (!av)
            const Center(child: Text('غير متوفر حالياً', style: TextStyle(color: C.red, fontWeight: FontWeight.w900)))
          else ...[
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(onPressed: q > 0 ? () => shop.change(it, -1) : null, icon: const Icon(Icons.remove_rounded)),
              SizedBox(width: 90, child: Text(q > 0 ? shop.qtyLabelOf(it, q) : '0', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
              IconButton.filled(onPressed: () => shop.change(it, 1), icon: const Icon(Icons.add_rounded)),
            ]),
            const SizedBox(height: 12),
            TextField(controller: note, maxLength: 80, decoration: const InputDecoration(labelText: 'ملاحظة على الصنف (مثال: بدون بصل)', prefixIcon: Icon(Icons.edit_note_rounded))),
            const SizedBox(height: 4),
            LuxButton(q > 0 ? 'تم • ${money(shop.lineTotal(it, q))}' : 'أضف إلى السلة', Icons.check_rounded, () {
              if (q == 0) shop.change(it, 1);
              shop.setNote(id, note.text);
              Navigator.pop(context);
            }),
          ],
          const SizedBox(height: 8),
        ]);
      },
    );
  }
}

// ---------------- تبويب السلة والطلب ----------------

class _CartTab extends StatefulWidget {
  final VoidCallback onSent;
  const _CartTab({required this.onSent});
  @override
  State<_CartTab> createState() => _CartTabState();
}

class _CartTabState extends State<_CartTab> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final notes = TextEditingController();
  final ref = TextEditingController();
  final coupon = TextEditingController();
  LatLng? loc;
  String payId = '';
  String receipt = '';
  bool busy = false, filled = false;

  void _prefill() {
    if (filled) return;
    final p = shop.profile;
    if (p.isEmpty) return;
    filled = true;
    name.text = '${p['name'] ?? cloud.name ?? ''}';
    phone.text = '${p['phone'] ?? ''}';
    address.text = '${p['address'] ?? ''}';
    if (p['lat'] is num && p['lng'] is num) loc = (lat: (p['lat'] as num).toDouble(), lng: (p['lng'] as num).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    _prefill();
    final ls = shop.lines;
    if (ls.isEmpty) return const Empty('السلة فارغة. أضف أصنافاً من القائمة.', icon: Icons.shopping_cart_outlined);
    final pays = shop.payments;
    if (payId.isEmpty || !pays.any((p) => '${p['id']}' == payId)) payId = '${pays.first['id']}';
    final pay = pays.firstWhere((p) => '${p['id']}' == payId);
    final sub = shop.subtotal, fee = shop.fee;
    final prepaid = '${pay['kind']}' != 'cod';
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
      const PageHead('طلبك'),
      for (final l in ls)
        LuxCard(
          child: Row(children: [
            _thumb(_d(l.$1['id']).toInt(), 54),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${l.$1['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                if ((shop.itemNotes[_d(l.$1['id']).toInt()] ?? '').isNotEmpty) Text('ملاحظة: ${shop.itemNotes[_d(l.$1['id']).toInt()]}', style: const TextStyle(color: C.orange, fontSize: 11, fontWeight: FontWeight.w700)),
                Text(money(shop.lineTotal(l.$1, l.$2)), style: const TextStyle(color: C.g2, fontWeight: FontWeight.w900)),
              ]),
            ),
            IconButton(
              tooltip: 'ملاحظة على الصنف',
              onPressed: () async {
                final id = _d(l.$1['id']).toInt();
                final tc = TextEditingController(text: shop.itemNotes[id] ?? '');
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    title: Text('${l.$1['name']}', style: const TextStyle(fontSize: 15)),
                    content: TextField(controller: tc, maxLength: 80, decoration: const InputDecoration(labelText: 'ملاحظتك (مثال: بدون بصل)')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
                    ],
                  ),
                );
                if (ok == true) shop.setNote(id, tc.text);
              },
              icon: Icon(Icons.edit_note_rounded, color: (shop.itemNotes[_d(l.$1['id']).toInt()] ?? '').isEmpty ? C.muted : C.orange),
            ),
            IconButton(onPressed: () => shop.change(l.$1, -1), icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 44, child: Text(shop.qtyLabelOf(l.$1, l.$2), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900))),
            IconButton(onPressed: () => shop.change(l.$1, 1), icon: Icon(Icons.add_circle_outline, color: C.accent)),
          ]),
        ),
      LuxCard(
        child: Column(children: [
          Row(children: [const Text('المجموع'), const Spacer(), Text(money(sub), style: const TextStyle(fontWeight: FontWeight.w800))]),
          Row(children: [const Text('رسوم التوصيل'), const Spacer(), Text(money(fee), style: const TextStyle(fontWeight: FontWeight.w800))]),
          const Divider(),
          Row(children: [
            const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w900)),
            const Spacer(),
            Text(money(sub + fee), style: TextStyle(fontWeight: FontWeight.w900, color: C.g, fontSize: 18)),
          ]),
          if (shop.minOrder > 0 && sub < shop.minOrder)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('الحد الأدنى للطلب ${money(shop.minOrder)}', style: const TextStyle(color: C.red, fontSize: 12, fontWeight: FontWeight.w800))),
        ]),
      ),
      const PageHead('بيانات التوصيل'),
      LuxCard(
        child: Column(children: [
          inp('الاسم', name),
          inp('رقم الهاتف', phone, type: TextInputType.phone),
          inp('العنوان بالتفصيل', address, lines: 2),
          Row(children: [
            Icon(Icons.location_on_rounded, color: loc == null ? C.muted : C.g2),
            const SizedBox(width: 6),
            Expanded(child: Text(loc == null ? 'موقعك على الخريطة (اختياري، يساعد الكابتن)' : 'تم تحديد موقعك ✓', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: loc == null ? C.muted : C.g2))),
            OutlinedButton(
              onPressed: () async {
                final r = await getMyLocation(context);
                if (r != null && mounted) setState(() => loc = r);
              },
              child: const Text('موقعي'),
            ),
          ]),
          const SizedBox(height: 12),
          inp('ملاحظات (اختياري)', notes, lines: 2),
          inp('كود خصم (اختياري)', coupon, hint: 'يُحتسب الخصم عند قبول المتجر لطلبك'),
        ]),
      ),
      const PageHead('طريقة الدفع'),
      LuxCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final p in pays)
            InkWell(
              onTap: () => setState(() => payId = '${p['id']}'),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: '${p['id']}' == payId ? C.tint : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: '${p['id']}' == payId ? C.accent : C.line, width: 2),
                ),
                child: Row(children: [
                  Icon('${p['id']}' == payId ? Icons.radio_button_checked : Icons.radio_button_off, color: C.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      Text(p['kind'] == 'cod' ? 'تدفع للكابتن عند الاستلام' : 'تحوّل المبلغ ثم تُدخل رقم العملية', style: TextStyle(color: C.muted, fontSize: 11)),
                    ]),
                  ),
                ]),
              ),
            ),
          if ('${pay['info'] ?? ''}'.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: C.goldTint, borderRadius: BorderRadius.circular(12)),
              child: SelectableText('${pay['info']}', style: const TextStyle(fontSize: 13, height: 1.7)),
            ),
          if (prepaid) ...[
            Text('حوّل ${money(sub + fee)} ثم أدخل رقم العملية أو أرفق صورة الإيصال.', style: const TextStyle(fontSize: 12, color: C.orange, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            inp('رقم العملية / المرجع${pay['needRef'] == true ? ' *' : ''}', ref),
            Row(children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await pickImageAsDataUrl(maxSide: 900);
                  if (d == null || !mounted) return;
                  if (d.length > 380000) return toast(context, 'الصورة كبيرة، اختر صورة أصغر');
                  setState(() => receipt = d);
                },
                icon: const Icon(Icons.receipt_long_rounded),
                label: Text(receipt.isEmpty ? 'إرفاق صورة الإيصال' : 'تم الإرفاق ✓'),
              ),
              if (receipt.isNotEmpty) TextButton(onPressed: () => setState(() => receipt = ''), child: const Text('حذف')),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 6),
      LuxButton(busy ? 'جاري الإرسال...' : 'إرسال الطلب • ${money(sub + fee)}', Icons.send_rounded, busy
          ? null
          : () async {
              if (name.text.trim().isEmpty) return toast(context, 'أدخل اسمك');
              if (phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 7) return toast(context, 'أدخل رقم هاتف صحيحاً');
              if (address.text.trim().length < 5) return toast(context, 'أدخل عنواناً واضحاً');
              if (prepaid && pay['needRef'] == true && ref.text.trim().isEmpty && receipt.isEmpty) return toast(context, 'أدخل رقم العملية أو أرفق الإيصال');
              setState(() => busy = true);
              final e = await shop.submit(
                name: name.text.trim(),
                phone: phone.text.trim(),
                address: address.text.trim(),
                notes: notes.text.trim(),
                pay: pay,
                ref: ref.text.trim(),
                receipt: receipt,
                coupon: coupon.text,
                loc: loc,
              );
              if (!mounted) return;
              setState(() => busy = false);
              if (e != null) return toast(context, e);
              notes.clear();
              coupon.clear();
              ref.clear();
              receipt = '';
              await _orderSuccess(context);
              if (mounted) widget.onSent();
            }),
    ]);
  }
}

// ---------------- تبويب الطلبات ----------------

Future<void> _orderSuccess(BuildContext context) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 750),
            curve: Curves.elasticOut,
            builder: (c, v, child) => Transform.scale(scale: v, child: child),
            child: Container(width: 86, height: 86, decoration: const BoxDecoration(color: C.g2, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 54)),
          ),
          const SizedBox(height: 18),
          const Text('تم إرسال طلبك!', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text('بانتظار قبول المتجر. تتابع حالة طلبك لحظة بلحظة من تبويب "طلباتي".', textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.7)),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تتبّع طلبي'))],
      ),
    );

class _OrdersTab extends StatelessWidget {
  final VoidCallback onReorder;
  const _OrdersTab({required this.onReorder});

  @override
  Widget build(BuildContext context) {
    final l = shop.orders;
    if (!shop.ordersLoaded && l.isEmpty) return const SkeletonList(count: 4);
    return RefreshIndicator(
      onRefresh: shop.refreshOrders,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(14, 14, 14, 24), children: [
        if (l.isEmpty) const Empty('لا توجد طلبات بعد', icon: Icons.receipt_long_outlined),
        for (final o in l) _card(context, o),
      ]),
    );
  }

  static const _steps = [('pending', 'الإرسال'), ('accepted', 'القبول'), ('preparing', 'التحضير'), ('delivering', 'في الطريق'), ('done', 'التسليم')];

  Widget _card(BuildContext context, Map<String, dynamic> o) {
    final st = '${o['status'] ?? 'pending'}';
    final col = _statusCol(st);
    final idx = _steps.indexWhere((s) => s.$1 == st);
    final bad = st == 'rejected' || st == 'cancelled';
    final at = DateTime.tryParse('${o['created'] ?? o['at'] ?? ''}')?.toLocal();
    final code = '${o['key'] ?? ''}'.length > 6 ? '${o['key']}'.substring('${o['key']}'.length - 6).toUpperCase() : '';
    return LuxCard(
      accent: col,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(_statusText(st), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: col))),
          if (o['orderNo'] != null) Text('#${o['orderNo']}', style: TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
        ]),
        if (at != null) Text('${dateText(at)} • رمز $code', style: TextStyle(color: C.muted, fontSize: 11)),
        const SizedBox(height: 6),
        Text('${o['items'] ?? ''}', style: const TextStyle(fontSize: 12.5, height: 1.6)),
        if (!bad) ...[
          const SizedBox(height: 10),
          Row(children: [
            for (var i = 0; i < _steps.length; i++)
              Expanded(
                child: Column(children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: i <= idx ? C.accent : C.line, shape: BoxShape.circle),
                    child: Icon(i <= idx ? Icons.check_rounded : Icons.circle, size: i <= idx ? 15 : 6, color: Colors.white),
                  ),
                  const SizedBox(height: 3),
                  Text(_steps[i].$2, style: TextStyle(fontSize: 10, fontWeight: i == idx ? FontWeight.w900 : FontWeight.w600, color: i <= idx ? C.g : C.muted)),
                ]),
              ),
          ]),
        ],
        if (st == 'rejected' && '${o['reason'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${o['reason']}', style: const TextStyle(color: C.red, fontWeight: FontWeight.w700, fontSize: 12.5))),
        if ('${o['captainName'] ?? ''}'.isNotEmpty && (st == 'delivering' || st == 'done'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.two_wheeler_rounded, size: 18, color: C.purple),
              const SizedBox(width: 6),
              Expanded(child: Text('الكابتن: ${o['captainName']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
              if ('${o['captainPhone'] ?? ''}'.isNotEmpty && st == 'delivering') TextButton.icon(onPressed: () => callPhone(context, '${o['captainPhone']}'), icon: const Icon(Icons.call_rounded, size: 18), label: const Text('اتصال')),
            ]),
          ),
        const Divider(height: 16),
        Row(children: [const Text('الإجمالي'), const Spacer(), Text(money(_d(o['total'])), style: TextStyle(fontWeight: FontWeight.w900, color: C.g))]),
        if (asMapList(o['lines']).isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () {
                final n = shop.reorder(asMapList(o['lines']));
                toast(context, n == 0 ? 'أصناف هذا الطلب غير متوفرة حالياً' : 'تمت إضافة $n صنف إلى السلة');
                if (n > 0) onReorder();
              },
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('أعد هذا الطلب'),
            ),
          ),
      ]),
    );
  }
}

// ---------------- تبويب حسابي ----------------

class _ProfileTab extends StatefulWidget {
  const _ProfileTab();
  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  final name = TextEditingController();
  final address = TextEditingController();
  LatLng? loc;
  bool filled = false, busy = false;

  @override
  Widget build(BuildContext context) {
    final p = shop.profile;
    if (!filled && p.isNotEmpty) {
      filled = true;
      name.text = '${p['name'] ?? cloud.name ?? ''}';
      address.text = '${p['address'] ?? ''}';
      if (p['lat'] is num && p['lng'] is num) loc = (lat: (p['lat'] as num).toDouble(), lng: (p['lng'] as num).toDouble());
    }
    final shopPhone = '${cloud.tenant?['phone'] ?? shop.menu?['phone'] ?? ''}';
    final nm = '${p['name'] ?? cloud.name ?? ''}'.trim();
    final photo = '${p['photo'] ?? ''}'.isEmpty ? null : _decodeImg('${p['photo']}');
    return RefreshIndicator(
      onRefresh: () async {
        await shop.loadProfile();
        await shop.loadMenu();
      },
      child: ListView(padding: const EdgeInsets.all(14), children: [
      Appear(
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: C.brandGradient, borderRadius: BorderRadius.circular(26), border: Border.all(color: C.gold.withOpacity(.5))),
          child: Row(children: [
            GestureDetector(
              onTap: () async {
                final d = await pickImageAsDataUrl(maxSide: 360);
                if (d == null || !mounted) return;
                if (d.length > 150000) return toast(context, 'الصورة كبيرة، اختر صورة أصغر');
                final ok = await shop.saveProfile({'photo': d});
                if (mounted) toast(context, ok ? 'تم تحديث صورتك ✓' : 'تعذّر حفظ الصورة');
              },
              child: Stack(children: [
                Container(
                  width: 68,
                  height: 68,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: C.gold, border: Border.all(color: Colors.white, width: 2)),
                  alignment: Alignment.center,
                  child: photo != null ? Image.memory(photo, width: 68, height: 68, fit: BoxFit.cover) : Text(nm.isEmpty ? '؟' : nm.characters.first, style: TextStyle(color: C.dark, fontSize: 26, fontWeight: FontWeight.w900)),
                ),
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: C.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)), child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white)),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nm.isEmpty ? 'عميلنا العزيز' : nm, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                if ('${p['phone'] ?? ''}'.isNotEmpty) Text('${p['phone']}', style: TextStyle(color: C.goldPale, fontSize: 12.5)),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 4),
      const PageHead('بياناتي'),
      LuxCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if ('${p['phone'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('الهاتف: ${p['phone']}', style: const TextStyle(fontWeight: FontWeight.w800))),
          inp('الاسم', name),
          inp('عنوان التوصيل الافتراضي', address, lines: 2),
          Row(children: [
            Icon(Icons.location_on_rounded, color: loc == null ? C.muted : C.g2),
            const SizedBox(width: 6),
            Expanded(child: Text(loc == null ? 'لم يُحدَّد موقع' : 'تم حفظ موقعك ✓', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: loc == null ? C.muted : C.g2))),
            OutlinedButton(
              onPressed: () async {
                final r = await getMyLocation(context);
                if (r != null && mounted) setState(() => loc = r);
              },
              child: const Text('موقعي الحالي'),
            ),
          ]),
          const SizedBox(height: 12),
          LuxButton(busy ? 'جاري الحفظ...' : 'حفظ', Icons.save_rounded, busy
              ? null
              : () async {
                  setState(() => busy = true);
                  final ok = await shop.saveProfile({'name': name.text.trim(), 'address': address.text.trim(), if (loc != null) 'lat': loc!.lat, if (loc != null) 'lng': loc!.lng});
                  if (!mounted) return;
                  setState(() => busy = false);
                  toast(context, ok ? 'تم الحفظ ✓' : 'تعذّر الحفظ');
                }),
        ]),
      ),
      if (shopPhone.isNotEmpty) ...[
        const PageHead('تواصل مع المتجر'),
        LuxCard(
          child: Row(children: [
            Expanded(child: Text(shopPhone, style: const TextStyle(fontWeight: FontWeight.w800))),
            IconButton(onPressed: () => callPhone(context, shopPhone), icon: Icon(Icons.call_rounded, color: C.accent)),
            IconButton(onPressed: () => sendWa(context, shopPhone, 'مرحباً'), icon: const Icon(Icons.chat_rounded, color: C.wa)),
          ]),
        ),
      ],
      const PageHead('المظهر والتطبيق'),
      LuxCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ThemeModeCard(),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () => checkForUpdate(context), icon: const Icon(Icons.system_update_alt_rounded), label: Text('التحقق من التحديثات • إصدار ${kBuild > 0 ? kBuild : '—'}')),
        ]),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalPage())),
        icon: const Icon(Icons.policy_rounded),
        label: const Text('الشروط وسياسة الخصوصية'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => confirmDeleteAccount(context),
        icon: const Icon(Icons.delete_forever_rounded, color: C.red),
        label: const Text('حذف حسابي', style: TextStyle(color: C.red)),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          if (await confirmDialog(context, 'تسجيل الخروج من حسابك؟', yes: 'خروج')) {
            shop.menu = null;
            await cloud.logout();
          }
        },
        icon: const Icon(Icons.logout_rounded, color: C.red),
        label: const Text('تسجيل الخروج', style: TextStyle(color: C.red)),
      ),
    ]),
    );
  }
}

class CustomerLocked extends StatelessWidget {
  final bool busy;
  final VoidCallback onRetry;
  const CustomerLocked({super.key, required this.busy, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final phone = '${cloud.tenant?['phone'] ?? ''}';
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: C.brandGradient),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(28)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.storefront_rounded, size: 60, color: C.orange),
              const SizedBox(height: 10),
              Text('${cloud.tenant?['name'] ?? kBrandName}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: C.g)),
              const SizedBox(height: 8),
              Text('المتجر لا يستقبل الطلبات حالياً. حاول لاحقاً أو تواصل معه.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.7)),
              const SizedBox(height: 16),
              LuxButton(busy ? 'جاري التحقق...' : 'إعادة المحاولة', Icons.refresh_rounded, busy ? null : onRetry),
              if (phone.isNotEmpty) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_rounded), label: Text('اتصال $phone')),
              ],
              TextButton(onPressed: () => cloud.logout(), child: const Text('تسجيل الخروج', style: TextStyle(color: C.red))),
            ]),
          ),
        ),
      ),
    );
  }
}
