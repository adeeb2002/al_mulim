# ربط Firebase (أندرويد)

بعد هذه الخطوات يعمل تسجيل الدخول بجوجل والمزامنة. دونها يعمل التطبيق محلياً فقط.

## 1. إنشاء المشروع
1. افتح https://console.firebase.google.com ثم **Add project**. خطة Spark المجانية تكفي للمزامنة.
2. من **Add app** اختر **Android**، واسم الحزمة بالضبط: `com.almulim.app.al_mulim`

## 2. بصمة SHA-1 (ضرورية لتسجيل الدخول بجوجل)
بصمة التجربة، على الكمبيوتر الذي تبني عليه:

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
```

أضف قيمة SHA1 في **Project settings** ← التطبيق ← **Add fingerprint**.
وعند النشر أضف أيضاً بصمة مفتاح release (القسم 6)، وبصمة Google Play App Signing إن نشرت على المتجر.

## 3. تفعيل الخدمات
- **Authentication** ← **Sign-in method** ← فعّل **Google**.
- **Firestore Database** ← **Create database** ← وضع **production**.

## 4. ملف الإعداد
بعد تفعيل Google وإضافة البصمة، نزّل `google-services.json` وضعه في `android/app/`.
(إن نزّلته قبلها فأعد تنزيله، وإلا نقصه معرّف تسجيل الدخول.)

## 5. قواعد الحماية
انسخ محتوى `firestore.rules` إلى **Firestore** ← **Rules** ثم **Publish**.

## 6. مفتاح التوقيع للنشر
أنشئ المفتاح مرة واحدة واحفظه مع كلمة سره في مكان آمن. ضياعه يمنع تحديث التطبيق
(ما لم تستخدم Google Play App Signing الذي يسمح بإعادة تعيين مفتاح الرفع).

```bash
keytool -genkeypair -v -keystore android/al-mulim-release.jks -alias al_mulim -keyalg RSA -keysize 2048 -validity 10000
```

ثم أنشئ الملف `android/key.properties` (مستثنى من git):

```properties
storeFile=al-mulim-release.jks
storePassword=كلمة_سر_المخزن
keyAlias=al_mulim
keyPassword=كلمة_سر_المفتاح
```

## 7. البناء

```bash
flutter build apk --release
```

## 8. تجربة المزامنة على جهازين
1. سجّل الدخول بالحساب نفسه على الجهازين.
2. أضف ملاحظة في الأول، ثم اضغط «مزامنة» في الثاني وتأكد من ظهورها.
3. عدّلها في الثاني وزامن الأول.
4. احذفها في أحدهما وزامن الآخر، ويجب ألا تعود.
5. أطفئ الإنترنت، عدّل، ثم أعده وتأكد من وصول التعديل.
6. امسح سجل الحاسبة وزامن، ويجب ألا يرجع.

## 9. رفع ملفات PDF (Cloud Storage)
- يتطلب خطة **Blaze** وبطاقة دفع. راجع الأسعار والحصة المجانية في
  https://firebase.google.com/pricing قبل التفعيل، واضبط **Budget alert** من Google Cloud Billing.
  (تنبيه الميزانية يُنبّهك فقط ولا يوقف الصرف.)
- **Storage** ← **Get started**، ثم تبويب **Rules** وانشر محتوى `storage.rules`.
  إن كان المشروع يستخدمه تطبيق آخر فادمج القواعد ولا تستبدلها.
- الرفع تلقائي عبر الواي فاي (يُغيَّر من نافذة المزامنة)، والتنزيل عند الطلب،
  وحد الملف 200 ميغابايت.
- حذف الكتاب يحذف ملفه من السحابة.
