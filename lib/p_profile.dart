part of 'main.dart';

// ====================================================================
//  الملف الشخصي للمالك + التحقق من التحديثات
// ====================================================================

/// يتحقق من وجود إصدار أحدث ويعرض النتيجة (للمالك والكابتن والعميل)
Future<void> checkForUpdate(BuildContext context) async {
  toast(context, 'جاري التحقق من التحديثات...');
  await cloud.loadTenant();
  await cloud.checkUpdate();
  if (!context.mounted) return;
  final meta = cloud.updateInfo ?? {};
  final latest = max((meta['latestBuild'] as num?)?.toInt() ?? 0, (cloud.tenant?['apkBuild'] as num?)?.toInt() ?? 0);
  final url = '${cloud.tenant?['apkUrl'] ?? ''}';
  final has = kBuild > 0 && latest > kBuild;
  final notes = '${meta['notes'] ?? ''}'.trim();
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(has ? Icons.system_update_rounded : Icons.verified_rounded, color: has ? C.orange : C.g2, size: 44),
      title: Text(has ? 'يتوفر تحديث جديد' : 'أنت على آخر إصدار', textAlign: TextAlign.center),
      content: Text(
        has
            ? 'الإصدار $latest متاح، وإصدارك الحالي $kBuild.${notes.isEmpty ? '' : '\n\n$notes'}${url.isEmpty ? '\n\nتواصل مع مزوّد الخدمة للحصول على رابط التحديث.' : ''}'
            : 'رقم إصدارك: ${kBuild > 0 ? kBuild : '—'}. لا توجد تحديثات حالياً.',
        textAlign: TextAlign.center,
        style: const TextStyle(height: 1.7),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        if (has && url.isNotEmpty)
          FilledButton.icon(
            onPressed: () async {
              try {
                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
              } catch (_) {}
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('تنزيل التحديث'),
          ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
      ],
    ),
  );
}

class OwnerProfilePage extends StatefulWidget {
  const OwnerProfilePage({super.key});
  @override
  State<OwnerProfilePage> createState() => _OwnerProfilePageState();
}

class _OwnerProfilePageState extends State<OwnerProfilePage> {
  late final AppStore s = context.read<AppStore>();
  late final owner = TextEditingController(text: s.settings.ownerName);
  late final name = TextEditingController(text: s.settings.storeName);
  late final phone = TextEditingController(text: s.settings.storePhone);
  late final address = TextEditingController(text: s.settings.storeAddress);

  Widget _meter(String label, int used, int max) {
    final unlimited = max <= 0;
    final v = unlimited ? 0.0 : (used / max).clamp(0.0, 1.0);
    final col = v >= .9 ? C.red : (v >= .7 ? C.orange : C.accent);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
          Text(unlimited ? '$used • غير محدود' : '$used / $max', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: col)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(borderRadius: BorderRadius.circular(9), child: LinearProgressIndicator(value: unlimited ? 0 : v, minHeight: 7, color: col, backgroundColor: C.line)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('ملفي الشخصي'), flexibleSpace: Container(decoration: BoxDecoration(gradient: C.brandGradient))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListenableBuilder(
            listenable: cloud,
            builder: (context, _) {
              final left = cloud.daysLeft;
              final exp = cloud.expiresAt;
              final stOk = cloud.lockState;
              final sup = cloud.support;
              final supPhone = '${sup['phone'] ?? ''}';
              final subCol = (left ?? 99) <= 3 ? C.red : ((left ?? 99) <= 7 ? C.orange : C.g2);
              return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 40), children: [
                Appear(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(gradient: C.brandGradient, borderRadius: BorderRadius.circular(26), border: Border.all(color: C.gold.withOpacity(.5))),
                    child: Row(children: [
                      Avatar(st.settings.ownerImage, size: 76),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(st.settings.ownerName, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 2),
                          Text(st.settings.storeName, style: TextStyle(color: C.gold, fontWeight: FontWeight.w800, fontSize: 13)),
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            Badge2('مالك المتجر', C.gold, solid: true),
                            if ('${cloud.plan['name'] ?? ''}'.isNotEmpty) Badge2('${cloud.plan['name']}', Colors.white, solid: false),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                Appear(
                  delay: 70,
                  child: LuxCard(
                    accent: subCol,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Icon(Icons.workspace_premium_rounded, color: C.gold),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('الاشتراك والاستهلاك', style: TextStyle(fontWeight: FontWeight.w900))),
                        Badge2(stOk == 'ok' ? 'نشط' : (stOk == 'grace' ? 'مهلة سماح' : 'متوقف'), stOk == 'ok' ? C.g2 : C.orange),
                      ]),
                      const SizedBox(height: 10),
                      if (exp != null) ...[
                        Text('ينتهي في ${dayKey(exp)}${left == null ? '' : left >= 0 ? ' — بعد $left يوم' : ' — منتهٍ'}', style: TextStyle(fontWeight: FontWeight.w800, color: subCol, fontSize: 13)),
                        const SizedBox(height: 6),
                        ClipRRect(borderRadius: BorderRadius.circular(9), child: LinearProgressIndicator(value: ((left ?? 0) / 30).clamp(0.0, 1.0), minHeight: 8, color: subCol, backgroundColor: C.line)),
                      ],
                      _meter('الطلبات هذا الشهر', st.ordersThisMonth(), cloud.maxOrders),
                      _meter('حسابات الكباتن', st.captains.where((c) => c.login != null).length, cloud.maxCaptains),
                      _meter('الأصناف', st.products.length, cloud.maxItems),
                      if (supPhone.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: OutlinedButton.icon(onPressed: () => callPhone(context, supPhone), icon: const Icon(Icons.call_rounded, size: 18), label: const Text('اتصال للتجديد'))),
                          const SizedBox(width: 8),
                          Expanded(child: OutlinedButton.icon(onPressed: () => sendWa(context, supPhone, 'مرحباً، أرغب بتجديد اشتراكي في $kBrandName (${st.settings.storeName})'), icon: const Icon(Icons.chat_rounded, size: 18, color: C.wa), label: const Text('واتساب'))),
                        ]),
                      ],
                    ]),
                  ),
                ),
                const PageHead('بياناتي وبيانات المتجر'),
                Appear(
                  delay: 140,
                  child: LuxCard(
                    child: Column(children: [
                      Row(children: [
                        Expanded(
                          child: ImagePickField(
                            value: st.settings.ownerImage,
                            label: 'صورتي',
                            circle: true,
                            size: 80,
                            maxSide: 400,
                            fallback: Icons.person_rounded,
                            onChanged: (v) {
                              s.setOwnerImage(v);
                              if (mounted) toast(context, v == null ? 'تم حذف الصورة' : 'تم تحديث صورتك');
                            },
                          ),
                        ),
                        Expanded(
                          child: ImagePickField(
                            value: st.settings.logoPath,
                            label: 'شعار المتجر',
                            circle: true,
                            size: 80,
                            maxSide: 400,
                            png: true,
                            fallback: Icons.eco_rounded,
                            onChanged: (v) {
                              s.setLogo(v);
                              if (mounted) toast(context, v == null ? 'تم حذف الشعار' : 'تم تحديث الشعار');
                            },
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      inp('اسم صاحب المتجر', owner),
                      inp('اسم المتجر', name),
                      inp('هاتف المتجر', phone, type: TextInputType.phone),
                      inp('العنوان / الشعار النصي', address, lines: 2),
                      LuxButton('حفظ التغييرات', Icons.save_rounded, () {
                        s.updateStore(name: name.text.trim(), phone: phone.text.trim(), address: address.text.trim(), ownerName: owner.text.trim());
                        toast(context, 'تم حفظ بياناتك');
                      }),
                    ]),
                  ),
                ),
                const PageHead('المظهر'),
                const Appear(delay: 200, child: LuxCard(child: ThemeModeCard())),
                const PageHead('الحساب'),
                Appear(
                  delay: 260,
                  child: LuxCard(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    child: Column(children: [
                      ListTile(
                        leading: Icon(Icons.system_update_alt_rounded, color: C.accent),
                        title: const Text('التحقق من التحديثات', style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('إصدارك الحالي: ${kBuild > 0 ? kBuild : '—'}', style: TextStyle(color: C.muted, fontSize: 12)),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => checkForUpdate(context),
                      ),
                      Divider(height: 1, color: C.line),
                      ListTile(
                        leading: Icon(Icons.lock_reset_rounded, color: C.accent),
                        title: const Text('تغيير كلمة المرور', style: TextStyle(fontWeight: FontWeight.w800)),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => showSheet(context, (_) => const ChangePwSheet()),
                      ),
                      Divider(height: 1, color: C.line),
                      ListTile(
                        leading: Icon(Icons.policy_rounded, color: C.accent),
                        title: const Text('الشروط وسياسة الخصوصية', style: TextStyle(fontWeight: FontWeight.w800)),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalPage())),
                      ),
                      Divider(height: 1, color: C.line),
                      ListTile(
                        leading: const Icon(Icons.logout_rounded, color: C.red),
                        title: const Text('تسجيل الخروج', style: TextStyle(fontWeight: FontWeight.w800, color: C.red)),
                        onTap: () async {
                          if (!await confirmDialog(context, 'تسجيل الخروج من هذا الجهاز؟', yes: 'خروج')) return;
                          s.stopCloud();
                          s.flush();
                          if (context.mounted) Navigator.pop(context);
                          await cloud.logout();
                        },
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                Center(child: Text('$kBrandName ${kBuild > 0 ? '• إصدار $kBuild' : ''}', style: TextStyle(color: C.muted, fontSize: 11.5, fontWeight: FontWeight.w700))),
              ]);
            },
          ),
        ),
      ),
    );
  }
}
