part of 'main.dart';

// ====================================================================
//  المنصة: تسجيل الدخول الموحّد + بوابة الاشتراك + تغيير كلمة المرور
// ====================================================================

class PlatformLogin extends StatefulWidget {
  const PlatformLogin({super.key});
  @override
  State<PlatformLogin> createState() => _PlatformLoginState();
}

class _PlatformLoginState extends State<PlatformLogin> {
  final id = TextEditingController();
  final pw = TextEditingController();
  final rn = TextEditingController();
  final rp = TextEditingController();
  final re = TextEditingController();
  final rpw = TextEditingController();
  final rpw2 = TextEditingController();
  bool hide = true, busy = false, register = false, agree = false;
  int taps = 0, fails = 0;
  DateTime? lockUntil;

  bool get canRegister => kTenantId.isNotEmpty && !kAdminBuild;

  Future<void> _go() async {
    final lu = lockUntil;
    if (lu != null && DateTime.now().isBefore(lu)) {
      return toast(context, 'محاولات كثيرة. انتظر ${lu.difference(DateTime.now()).inSeconds + 1} ثانية');
    }
    if (id.text.trim().isEmpty || pw.text.isEmpty) return toast(context, 'أدخل بيانات الدخول');
    setState(() => busy = true);
    final e = await cloud.login(id.text, pw.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (e != null) {
      fails++;
      if (fails >= 5) lockUntil = DateTime.now().add(Duration(seconds: 30 * (fails - 4)));
      toast(context, e);
    }
  }

  Future<void> _register() async {
    if (!agree) return toast(context, 'وافق على الشروط وسياسة الخصوصية أولاً');
    if (rpw.text != rpw2.text) return toast(context, 'كلمتا المرور غير متطابقتين');
    setState(() => busy = true);
    final e = await cloud.registerCustomer(rn.text, rp.text, rpw.text, re.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (e != null) toast(context, e);
  }

  Future<void> _forgot() async {
    final c = TextEditingController(text: id.text.contains('@') ? id.text.trim() : '');
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('استرجاع كلمة المرور'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('أدخل البريد الإلكتروني المسجّل لحسابك فيصلك رابط لتعيين كلمة مرور جديدة.\nإن كان دخولك برقم الهاتف أو باسم مستخدم بدون بريد فتواصل مع المتجر أو مزوّد الخدمة.',
              style: TextStyle(fontSize: 12, color: C.muted, height: 1.6)),
          const SizedBox(height: 10),
          TextField(controller: c, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    if (!c.text.contains('@') || c.text.trim().endsWith('@dar.app')) return toast(context, 'هذا الحساب بلا بريد استرجاع، تواصل مع المتجر');
    final e = await cloud.sendReset(c.text);
    if (mounted) toast(context, e ?? 'تم إرسال رابط الاسترجاع إلى بريدك ✓');
  }

  Future<void> _bootstrap() async {
    final em = TextEditingController();
    final pp = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('إنشاء مدير المنصة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('يعمل مرة واحدة فقط لأول مدير. استخدم بريداً حقيقياً وكلمة مرور قوية.', style: TextStyle(fontSize: 12, color: C.muted)),
          const SizedBox(height: 10),
          TextField(controller: em, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد')),
          const SizedBox(height: 10),
          TextField(controller: pp, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور (8 فأكثر)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final e = await cloud.bootstrapSuper(em.text, pp.text);
    if (mounted && e != null) toast(context, e);
  }

  Widget _pwField(TextEditingController c, String label, {ValueChanged<String>? submit}) => TextField(
        controller: c,
        obscureText: hide,
        onSubmitted: submit,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => hide = !hide)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: C.brandGradient),
        child: Stack(children: [
          Positioned(top: -80, left: -60, child: Container(width: 240, height: 240, decoration: BoxDecoration(shape: BoxShape.circle, color: C.gold.withOpacity(.08)))),
          Positioned(bottom: -90, right: -70, child: Container(width: 280, height: 280, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.05)))),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Appear(
                child: AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: Container(
                constraints: const BoxConstraints(maxWidth: 430),
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: C.card,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 24))],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  GestureDetector(
                    onTap: () {
                      if (kAdminBuild && ++taps >= 7) {
                        taps = 0;
                        _bootstrap();
                      }
                    },
                    child: const Avatar(null, size: 92, fallback: Icons.home_rounded),
                  ),
                  const SizedBox(height: 12),
                  Text(kBrandName, textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: C.g)),
                  Text(kAdminBuild ? 'لوحة إدارة المنصة' : (canRegister ? 'مرحباً بك' : 'سجّل الدخول بحسابك'), style: TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 16),
                  if (canRegister) ...[
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('تسجيل الدخول')),
                        ButtonSegment(value: true, label: Text('حساب جديد')),
                      ],
                      selected: {register},
                      onSelectionChanged: (v) => setState(() => register = v.first),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (!register) ...[
                    TextField(
                      controller: id,
                      autocorrect: false,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(labelText: canRegister ? 'رقم الهاتف أو اسم الدخول أو البريد' : 'اسم الدخول أو البريد', prefixIcon: const Icon(Icons.person_outline)),
                    ),
                    const SizedBox(height: 12),
                    _pwField(pw, 'كلمة المرور', submit: (_) => _go()),
                    const SizedBox(height: 16),
                    LuxButton(busy ? 'جاري الدخول...' : 'تسجيل الدخول', Icons.login_rounded, busy ? null : _go),
                    const SizedBox(height: 6),
                    TextButton(onPressed: _forgot, child: const Text('نسيت كلمة المرور؟')),
                  ] else ...[
                    TextField(controller: rn, decoration: const InputDecoration(labelText: 'الاسم', prefixIcon: Icon(Icons.person_outline))),
                    const SizedBox(height: 10),
                    TextField(controller: rp, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف', prefixIcon: Icon(Icons.phone_outlined))),
                    const SizedBox(height: 10),
                    TextField(controller: re, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد (اختياري، لاسترجاع كلمة المرور)', prefixIcon: Icon(Icons.email_outlined))),
                    const SizedBox(height: 10),
                    _pwField(rpw, 'كلمة المرور (6 أحرف فأكثر)'),
                    const SizedBox(height: 10),
                    _pwField(rpw2, 'تأكيد كلمة المرور', submit: (_) => _register()),
                    const SizedBox(height: 8),
                    Row(children: [
                      Checkbox(value: agree, activeColor: C.accent, onChanged: (v) => setState(() => agree = v ?? false)),
                      Expanded(
                        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                          const Text('أوافق على ', style: TextStyle(fontSize: 12.5)),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalPage())),
                            child: Text('الشروط وسياسة الخصوصية', style: TextStyle(fontSize: 12.5, color: C.accent, fontWeight: FontWeight.w900, decoration: TextDecoration.underline)),
                          ),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    LuxButton(busy ? 'جاري الإنشاء...' : 'إنشاء حساب', Icons.person_add_alt_1, busy ? null : _register),
                    const SizedBox(height: 6),
                    Text('بعد إنشاء الحساب تطلب مباشرة من قائمة المتجر.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 11.5)),
                  ],
                  const SizedBox(height: 14),
                  Text(kBuild > 0 ? '$kBrandName • إصدار $kBuild' : kBrandName, style: TextStyle(color: C.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                ]),
              ),
              ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------- بوابة الاشتراك ----------------

class TenantGate extends StatefulWidget {
  final Widget child;
  const TenantGate({super.key, required this.child});
  @override
  State<TenantGate> createState() => _TenantGateState();
}

class _TenantGateState extends State<TenantGate> {
  Timer? timer, clockTimer;
  bool tried = false, loading = false, updHidden = false;

  @override
  void initState() {
    super.initState();
    _check();
    timer = Timer.periodic(const Duration(minutes: 20), (_) => _check());
    clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      cloud.tickClock();
      ErrorReporter.flush();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (loading) return;
    setState(() => loading = true);
    await cloud.loadTenant();
    if (!mounted) return;
    final st = context.read<AppStore>();
    st.applyTenant(cloud.tenant);
    await cloud.checkUpdate();
    if (!mounted) return;
    setState(() {
      loading = false;
      tried = true;
    });
    if (cloud.isOwner) {
      st.syncTenantLogo();
      _reminder();
    }
    if (cloud.isOwner || cloud.isCaptain) _announce();
  }

  void _reminder() {
    final left = cloud.daysLeft;
    if (left == null || left > 3) return;
    final day = dayKey(DateTime.fromMillisecondsSinceEpoch(cloud.trustedNowMs));
    if (cloud.remDay == day) return;
    cloud.remDay = day;
    cloud.tickClock();
    if (!mounted) return;
    final phone = '${cloud.support['phone'] ?? ''}';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(left <= 0 ? 'انتهى اشتراكك' : 'اشتراكك على وشك الانتهاء'),
        content: Text(left <= 0
            ? 'انتهت مدة اشتراكك وتبدأ مهلة السماح. جدّد الآن حتى لا تتوقف الخدمة${phone.isEmpty ? '.' : ' — تواصل: $phone'}'
            : 'ينتهي اشتراكك بعد $left يوم. جدّد حتى لا تتوقف الخدمة${phone.isEmpty ? '.' : ' — تواصل: $phone'}'),
        actions: [
          if (phone.isNotEmpty) TextButton(onPressed: () => callPhone(ctx, phone), child: const Text('اتصال')),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً')),
        ],
      ),
    );
  }

  Future<void> _announce() async {
    final l = await cloud.fetchAnnouncements();
    final mine = l.where((a) => '${a['target'] ?? 'all'}' == 'all' || '${a['target']}' == cloud.tid).toList();
    if (mine.isEmpty) return;
    final last = mine.last;
    final id = '${last['_id']}';
    if (id.compareTo(cloud.annSeen) <= 0) return;
    cloud.annSeen = id;
    cloud.tickClock();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(children: [
          Icon(Icons.campaign_rounded, color: C.accent),
          const SizedBox(width: 8),
          Expanded(child: Text('${last['title'] ?? 'رسالة من $kBrandName'}')),
        ]),
        content: SingleChildScrollView(child: Text('${last['body'] ?? ''}', style: const TextStyle(height: 1.7))),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً'))],
      ),
    );
  }

  Future<void> _openApk() async {
    final url = '${cloud.tenant?['apkUrl'] ?? ''}';
    if (url.isEmpty) return toast(context, 'تواصل مع مزوّد الخدمة للحصول على رابط التحديث');
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر فتح الرابط');
    }
  }

  Widget _banner(String text, Color col, bool top, {String? action, VoidCallback? onAction, VoidCallback? onClose}) => Material(
        color: col,
        child: SafeArea(
          top: top,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(children: [
              Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
              if (action != null) TextButton(onPressed: onAction, style: TextButton.styleFrom(foregroundColor: Colors.white), child: Text(action, style: const TextStyle(fontWeight: FontWeight.w900))),
              if (onClose != null) IconButton(visualDensity: VisualDensity.compact, onPressed: onClose, icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final st = cloud.lockState;
        if (st == 'unverified' && !tried) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (st == 'unverified' || st == 'locked' || st == 'suspended' || st == 'offline') {
          return LockedScreen(state: st, busy: loading, onRetry: _check);
        }
        final meta = cloud.updateInfo ?? {};
        // أحدث إصدار: الأعلى بين الإعداد العام وما بُني لهذا المتجر تحديداً
        final latest = max((meta['latestBuild'] as num?)?.toInt() ?? 0, (cloud.tenant?['apkBuild'] as num?)?.toInt() ?? 0);
        final minB = (meta['minBuild'] as num?)?.toInt() ?? 0;
        if (kBuild > 0 && minB > kBuild) {
          return Scaffold(
            body: Container(
              decoration: BoxDecoration(gradient: C.brandGradient),
              child: Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(28)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.system_update_rounded, size: 60, color: C.orange),
                    const SizedBox(height: 10),
                    const Text('يلزم تحديث التطبيق', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text('${meta['notes'] ?? 'صدر إصدار جديد ولا يعمل هذا الإصدار بعد الآن.'}', textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.7)),
                    const SizedBox(height: 16),
                    LuxButton('تنزيل التحديث', Icons.download_rounded, _openApk),
                  ]),
                ),
              ),
            ),
          );
        }
        final banners = <Widget>[];
        final left = cloud.isOwner ? cloud.daysLeft : null;
        if (st == 'grace' && cloud.isOwner) {
          banners.add(_banner('انتهى اشتراكك. ستتوقف الخدمة قريباً، جدّد الآن للاستمرار.', C.red, banners.isEmpty));
        } else if (left != null && left <= 7) {
          banners.add(_banner('ينتهي اشتراكك بعد ${left <= 0 ? 'أقل من يوم' : '$left يوم'}. تواصل مع ${cloud.support['phone'] ?? 'مزوّد الخدمة'} للتجديد.', C.orange, banners.isEmpty));
        }
        if (kBuild > 0 && latest > kBuild && !updHidden) {
          banners.add(_banner('يتوفر تحديث جديد للتطبيق', C.blue, banners.isEmpty, action: 'تنزيل', onAction: _openApk, onClose: () => setState(() => updHidden = true)));
        }
        if (banners.isEmpty) return widget.child;
        return Column(children: [
          ...banners,
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: widget.child)),
        ]);
      },
    );
  }
}

class LockedScreen extends StatelessWidget {
  final String state;
  final bool busy;
  final VoidCallback onRetry;
  const LockedScreen({super.key, required this.state, required this.busy, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (cloud.isCustomer) return CustomerLocked(busy: busy, onRetry: onRetry);
    final sup = cloud.support;
    final phone = '${sup['phone'] ?? ''}';
    final (icon, title, body) = switch (state) {
      'locked' => (Icons.lock_clock_rounded, 'انتهى الاشتراك', 'انتهت مدة اشتراكك ومهلة السماح. جدّد اشتراكك لاستعادة الوصول، وبياناتك محفوظة وستعود كما هي.'),
      'suspended' => (Icons.pause_circle_rounded, 'تم تعليق الحساب', 'تم تعليق حسابك مؤقتاً. تواصل مع مزوّد الخدمة لمعرفة السبب وإعادة التفعيل.'),
      'offline' => (Icons.wifi_off_rounded, 'يلزم الاتصال بالإنترنت', 'مرّت أيام بدون التحقق من اشتراكك. اتصل بالإنترنت ثم اضغط إعادة المحاولة.'),
      _ => (Icons.cloud_off_rounded, 'تعذّر التحقق من الاشتراك', 'تأكد من اتصالك بالإنترنت ثم أعد المحاولة.'),
    };
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: C.brandGradient),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 430),
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(28)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 64, color: C.orange),
                const SizedBox(height: 12),
                Text(title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: C.g)),
                const SizedBox(height: 8),
                Text(body, textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.7, fontSize: 13)),
                if (cloud.expiresAt != null && (state == 'locked')) Padding(padding: const EdgeInsets.only(top: 8), child: Text('انتهى في: ${dayKey(cloud.expiresAt!)}', style: const TextStyle(fontWeight: FontWeight.w800))),
                const SizedBox(height: 18),
                LuxButton(busy ? 'جاري التحقق...' : 'إعادة المحاولة', Icons.refresh_rounded, busy ? null : onRetry),
                if (phone.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_rounded), label: const Text('اتصال'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => sendWa(context, phone, 'مرحباً، أرغب بتجديد اشتراكي في $kBrandName (${cloud.tenant?['name'] ?? ''})'),
                        icon: const Icon(Icons.chat_rounded, color: C.wa),
                        label: const Text('واتساب'),
                      ),
                    ),
                  ]),
                ],
                const SizedBox(height: 8),
                TextButton(onPressed: () => cloud.logout(), child: const Text('تسجيل الخروج', style: TextStyle(color: C.red))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- تغيير كلمة المرور ----------------

class ChangePwSheet extends StatefulWidget {
  const ChangePwSheet({super.key});
  @override
  State<ChangePwSheet> createState() => _ChangePwSheetState();
}

class _ChangePwSheetState extends State<ChangePwSheet> {
  final old = TextEditingController();
  final p1 = TextEditingController();
  final p2 = TextEditingController();
  bool busy = false;
  String? err;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('تغيير كلمة المرور', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: C.g)),
      const SizedBox(height: 6),
      Text('8 أحرف على الأقل، تحتوي حروفاً وأرقاماً، ولا تتضمن اسم دخولك.', style: TextStyle(color: C.muted, fontSize: 12)),
      const SizedBox(height: 12),
      inp('كلمة المرور الحالية', old, obscure: true),
      inp('كلمة المرور الجديدة', p1, obscure: true),
      inp('تأكيد كلمة المرور الجديدة', p2, obscure: true),
      if (err != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(err!, style: const TextStyle(color: C.red, fontWeight: FontWeight.w800, fontSize: 12))),
      LuxButton(busy ? 'جاري الحفظ...' : 'حفظ', Icons.save_rounded, busy
          ? null
          : () async {
              if (p1.text != p2.text) return setState(() => err = 'كلمتا المرور غير متطابقتين');
              setState(() {
                busy = true;
                err = null;
              });
              final e = await cloud.changePassword(old.text, p1.text);
              if (!mounted) return;
              if (e != null) {
                setState(() {
                  busy = false;
                  err = e;
                });
                return;
              }
              Navigator.pop(context);
              toast(context, 'تم تغيير كلمة المرور ✓');
            }),
      const SizedBox(height: 8),
    ]);
  }
}


// ====================================================================
//  تتبّع الأخطاء: يلتقط أي خطأ ويرسله لمدير المنصة
// ====================================================================

class ErrorReporter {
  static final List<Map<String, dynamic>> _queue = [];
  static String _last = '';
  static DateTime _lastAt = DateTime(2000);
  static bool _sending = false;

  static Future<File> _f() async => File('${(await getApplicationDocumentsDirectory()).path}/error_queue.json');

  static Future<void> init() async {
    try {
      final f = await _f();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is List) _queue.addAll([for (final e in j) if (e is Map) Map<String, dynamic>.from(e)]);
      }
    } catch (_) {}
    final prev = FlutterError.onError;
    FlutterError.onError = (d) {
      prev?.call(d);
      report(d.exception, d.stack, where: 'flutter');
    };
    WidgetsBinding.instance.platformDispatcher.onError = (e, st) {
      report(e, st, where: 'platform');
      return true;
    };
  }

  static Future<void> _persist() async {
    try {
      await (await _f()).writeAsString(jsonEncode(_queue));
    } catch (_) {}
  }

  static void report(Object e, StackTrace? st, {String where = ''}) {
    try {
      final msg = '$e';
      if (msg == _last && DateTime.now().difference(_lastAt).inSeconds < 30) return;
      _last = msg;
      _lastAt = DateTime.now();
      final stack = '${st ?? ''}';
      _queue.add({
        'msg': msg.length > 500 ? msg.substring(0, 500) : msg,
        'stack': stack.length > 2000 ? stack.substring(0, 2000) : stack,
        'where': where,
        'build': kBuild,
        'role': cloud.role ?? '',
        'ts': DateTime.now().toIso8601String(),
      });
      if (_queue.length > 30) _queue.removeAt(0);
      _persist();
      flush();
    } catch (_) {}
  }

  /// يرسل الأخطاء المحفوظة عند توفر الدخول والاتصال
  static Future<void> flush() async {
    if (_sending || _queue.isEmpty || !cloud.signedIn) return;
    final target = cloud.isSuper ? '_platform' : (cloud.tid ?? '');
    if (target.isEmpty) return;
    _sending = true;
    try {
      for (final it in List<Map<String, dynamic>>.from(_queue)) {
        final ok = await cloud.adminPost('errorLogs/$target', {...it, 'at': {'.sv': 'timestamp'}});
        if (!ok) break;
        _queue.remove(it);
      }
      await _persist();
    } catch (_) {
    } finally {
      _sending = false;
    }
  }
}
