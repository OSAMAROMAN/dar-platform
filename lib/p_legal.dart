part of 'main.dart';

// ====================================================================
//  الشروط وسياسة الخصوصية + حذف الحساب
// ====================================================================

const String kDefaultTerms = '''شروط الاستخدام

1) التعريف
هذا التطبيق وسيلة تربطك بالمتجر لعرض منتجاته وإرسال طلباتك ومتابعتها. المتجر هو المسؤول عن منتجاته وأسعاره وتوفرها ومواعيد تجهيزها وتوصيلها.

2) حسابك
- أنت مسؤول عن صحة بياناتك (الاسم والهاتف والعنوان) وعن سرية كلمة مرورك.
- يحق للمتجر تقييد حسابك أو إيقافه عند إساءة الاستخدام أو إرسال طلبات وهمية.

3) الطلبات
- لا يُعد الطلب مؤكداً إلا بعد قبول المتجر له. وللمتجر حق رفضه أو تعديله عند عدم توفر صنف.
- الأسعار والتوفر قابلة للتغيير، والسعر المعتمد هو سعر المتجر عند قبول الطلب.

4) الدفع
يتم الدفع بينك وبين المتجر مباشرة (عند الاستلام أو بتحويل حسب ما يحدده المتجر). مزوّد التطبيق ليس طرفاً في عملية الدفع ولا يتحصّل أي مبلغ منك.

5) التوصيل
يتم عبر كباتن المتجر، والمواعيد تقديرية.

6) حدود المسؤولية
مزوّد التطبيق يقدّم أداة تقنية فقط، ولا يتحمل مسؤولية جودة المنتجات أو التأخير أو النزاعات بينك وبين المتجر.

7) للمتاجر المشتركة
الاشتراك شهري ويتجدد بالسداد. عند انتهائه وانقضاء مهلة السماح يتوقف التطبيق عن العمل، وتبقى بيانات المتجر محفوظة مدة محدودة بعد الإيقاف حتى يجدد أو يطلب حذفها.

8) التعديل
قد تتغير هذه الشروط، واستمرارك في استخدام التطبيق يعني موافقتك على النسخة المحدّثة.''';

const String kDefaultPrivacy = '''سياسة الخصوصية

1) البيانات التي نجمعها
- الاسم ورقم الهاتف، والبريد الإلكتروني إن أدخلته.
- عنوان التوصيل وموقعك على الخريطة (فقط عندما تضغط زر تحديد الموقع).
- سجل طلباتك، وصورة إيصال التحويل إن أرفقتها.

2) لماذا نستخدمها
لتنفيذ طلبك وتوصيله والتواصل معك، ولتمكين المتجر من إدارة حساباته.

3) من يطّلع عليها
- المتجر الذي تطلب منه، والكابتن المكلّف بتوصيل طلبك (الاسم والهاتف والعنوان والموقع).
- تُخزَّن بياناتك على خدمة سحابية موثوقة (Google Firebase) بتشفير أثناء النقل.
- لا نبيع بياناتك ولا نستخدمها للإعلانات.

4) الصلاحيات
يطلب التطبيق إذن الموقع فقط عند استخدامك زر "موقعي"، ويطلب الوصول للصور فقط عند إرفاق إيصال أو صورة.

5) الاحتفاظ والحذف
- يمكنك حذف حسابك في أي وقت من: حسابي ← حذف حسابي. فتُحذف بياناتك الشخصية وسجل طلباتك من حسابك.
- قد يحتفظ المتجر بسجل الطلبات المنفّذة لأغراضه المحاسبية والقانونية.

6) الأمان
نستخدم وسائل حماية معقولة، ولا يمكن ضمان الأمان المطلق عبر الإنترنت.

7) التواصل
لأي استفسار عن بياناتك تواصل مع المتجر أو مع مزوّد التطبيق.''';

class LegalPage extends StatefulWidget {
  const LegalPage({super.key});
  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  String terms = kDefaultTerms, privacy = kDefaultPrivacy;

  @override
  void initState() {
    super.initState();
    cloud.fetchLegal().then((m) {
      if (!mounted || m == null) return;
      setState(() {
        if ('${m['terms'] ?? ''}'.trim().isNotEmpty) terms = '${m['terms']}';
        if ('${m['privacy'] ?? ''}'.trim().isNotEmpty) privacy = '${m['privacy']}';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الشروط والخصوصية'),
          flexibleSpace: Container(decoration: BoxDecoration(gradient: C.brandGradient)),
          bottom: TabBar(
            indicatorColor: C.gold,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: const [Tab(text: 'الشروط'), Tab(text: 'الخصوصية')],
          ),
        ),
        body: TabBarView(children: [
          ListView(padding: const EdgeInsets.all(18), children: [SelectableText(terms, style: const TextStyle(height: 1.9, fontSize: 14))]),
          ListView(padding: const EdgeInsets.all(18), children: [SelectableText(privacy, style: const TextStyle(height: 1.9, fontSize: 14))]),
        ]),
      ),
    );
  }
}

/// حذف حساب العميل نهائياً (يتطلب كلمة المرور)
Future<void> confirmDeleteAccount(BuildContext context) async {
  final pw = TextEditingController();
  String? err;
  var busy = false;
  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('حذف حسابي', style: TextStyle(color: C.red)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('سيُحذف حسابك وبياناتك الشخصية وسجل طلباتك من التطبيق نهائياً ولا يمكن التراجع. قد يحتفظ المتجر بسجل الطلبات المنفّذة لأغراضه المحاسبية.',
                style: TextStyle(fontSize: 12.5, height: 1.7)),
            const SizedBox(height: 10),
            TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور للتأكيد')),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: C.red, fontWeight: FontWeight.w800, fontSize: 12))),
          ]),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.red),
            onPressed: busy
                ? null
                : () async {
                    set(() {
                      busy = true;
                      err = null;
                    });
                    await shop.wipeLocal();
                    final e = await cloud.deleteMyAccount(pw.text);
                    if (e != null) {
                      set(() {
                        busy = false;
                        err = e;
                      });
                      return;
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
            child: Text(busy ? 'جاري الحذف...' : 'حذف نهائي'),
          ),
        ],
      ),
    ),
  );
}

class _LegalCard extends StatefulWidget {
  const _LegalCard();
  @override
  State<_LegalCard> createState() => _LegalCardState();
}

class _LegalCardState extends State<_LegalCard> {
  final terms = TextEditingController();
  final privacy = TextEditingController();

  @override
  void initState() {
    super.initState();
    cloud.fetchLegal().then((m) {
      if (!mounted) return;
      setState(() {
        terms.text = '${m?['terms'] ?? ''}'.isEmpty ? kDefaultTerms : '${m!['terms']}';
        privacy.text = '${m?['privacy'] ?? ''}'.isEmpty ? kDefaultPrivacy : '${m!['privacy']}';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return LuxCard(
      child: Column(children: [
        const Text('نص افتراضي جاهز. راجعه مع مختص قانوني وعدّله بما يناسب نشاطك وبلدك. يظهر للعملاء عند التسجيل وفي حسابهم.', style: TextStyle(color: C.muted, fontSize: 12, height: 1.6)),
        const SizedBox(height: 8),
        inp('الشروط', terms, lines: 8),
        inp('سياسة الخصوصية', privacy, lines: 8),
        LuxButton('حفظ', Icons.save_rounded, () async {
          final ok = await cloud.adminPut('platform/legal', {'terms': terms.text.trim(), 'privacy': privacy.text.trim()});
          if (ok) cloud.audit('info', 'الشروط والخصوصية');
          if (mounted) toast(context, ok ? 'تم الحفظ' : 'تعذّر الحفظ');
        }),
        const SizedBox(height: 6),
        OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalPage())), icon: const Icon(Icons.visibility_rounded), label: const Text('معاينة')),
      ]),
    );
  }
}
