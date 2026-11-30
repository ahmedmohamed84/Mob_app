# AERQON ERP Mobile App (Connected to Best Choice REST API v1)

نسخة مستقلة وكاملة من تطبيق الموبايل مربوطة 100% بواجهة **REST API v1** الخاصة بنظام **Best Choice Ready-Mix Concrete ERP**، مع إزالة كافة تبعيات Firebase وجعل **رابط السيرفر قابلاً للتعديل والفحص المباشر** من داخل التطبيق.

## أبرز المميزات
1. **تعديل رابط السيرفر من الإعدادات وشاشة الدخول (`ServerSettingsSheet`):**
   - يمكن لأي عميل أو موظف إدخال أو تغيير رابط موقع المحطة في أي وقت (سواء دومين سحابي `https://...` أو شبكة محلية `http://192.168.x.x/...`).
   - يقوم التطبيق تلقائياً بتنظيف الرابط (حتى لو تم لصق رابط `/admin/login`) وربطه بمسار `/api/v1` مع زر **فحص الاتصال المباشر**.
2. **صفر حسابات محلية خاطئة (100% Server-Side Accounting):**
   - كافة أرصدة العملاء، الموردين، الخزائن المتعددة، عهدة الأسمنت، والمخزون تُقرأ وتُحدَّث حصرياً عبر محرك Laravel المحاسبي على السيرفر.
3. **دعم الفروع المتعددة والصلاحيات والترخيص الديناميكي:**
   - إرسال ترويسة `X-Branch-Id` (`all` أو رقم الفرع) ومبدّل فروع فوري في أعلى التطبيق.
   - قراءة الوحدات المرخصة (`enabled_features`) وصلاحيات المستخدم (`roles` & `permissions`) تلقائياً من `/api/v1/auth/login` و `/api/v1/auth/me`.
4. **محرك التحليل واتخاذ القرار (`Mixora Intelligence`):**
   - البرمجة الخطية `Simplex LP` لتعظيم هامش الإنتاج حسب المخزون الفعلي، وربحية العملاء، وكمية الطلب الاقتصادية `EOQ`، ومحاكاة سيناريوهات `ماذا لو` مربوطة ببيانات السيرفر الحية.

## التشغيل وبناء ملف APK للأندرويد
```powershell
cd D:\xampp\htdocs\bestchoice\_DEVELOPER_ONLY_\bestchoice_mobile_app
D:\flutter\bin\flutter.bat pub get
D:\flutter\bin\flutter.bat run -d chrome   # للتجربة السريعة على المتصفح أو محاكي أندرويد
D:\flutter\bin\flutter.bat build apk --release
```
يتم حفظ ملف الـ APK الجاهز للتثبيت في:
`build/app/outputs/flutter-apk/app-release.apk`
