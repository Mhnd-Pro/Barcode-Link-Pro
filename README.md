# Barcode Link

<div dir="rtl">

## العربية

**Barcode Link** تطبيق Flutter يربط هاتفًا ماسحًا للباركود بجهاز كمبيوتر عبر الشبكة المحلية، وينقل قيمة الباركود إلى الحقل النشط دون الحاجة إلى الكتابة يدويًا.

يتكون المشروع من تطبيقين في قاعدة واحدة:

- **تطبيق الهاتف:** يقرأ الباركود وQR Code من الكاميرا ويرسلها عبر TCP.
- **تطبيق الكمبيوتر:** يستقبل القيم ويكتبها في النافذة النشطة، مع إمكانية إضافة مفتاح Enter.

> الإدخال المباشر مدعوم على Windows وLinux. على Linux يعتمد على أدوات النظام المثبتة، وقد يختلف دعم Wayland حسب بيئة سطح المكتب.

</div>

## English

**Barcode Link** is a Flutter application that connects a phone barcode scanner to a computer over the local network and sends the scanned value to the active input field without manual typing.

The project contains two applications in a single codebase:

- **Phone application:** scans barcodes and QR codes with the camera and sends them over TCP.
- **Computer application:** receives scanned values and types them into the active window, optionally pressing Enter.

> Direct text input is supported on Windows and Linux. Linux support depends on installed system tools, and Wayland support varies by desktop environment.

---

# الميزات | Features

<div dir="rtl">

## العربية

- قراءة الباركود وQR Code من الكاميرا.
- إرسال البيانات عبر الشبكة المحلية دون اتصال بالإنترنت.
- دعم النصوص العربية وحروف Unicode.
- منع تكرار قراءة الباركود نفسه خلال 1.2 ثانية.
- تشغيل صوت واهتزاز عند اكتشاف رمز.
- خيار إدراج مفتاح Enter تلقائيًا بعد كل باركود.
- إخفاء نافذة التطبيق إلى منطقة الإشعارات على Windows عند اتصال الهاتف.
- الإدخال المباشر على Linux عبر `xdotool` في X11 أو `wtype`/`ydotool` في Wayland.
- تأكيد الاستلام من جهاز الكمبيوتر عبر بروتوكول JSON بسيط.
- اختبارات مدمجة لوحدة TCP وبروتوكول المسح.

</div>

## English

- Scan barcodes and QR codes with the camera.
- Send data over the local network without internet access.
- Support Arabic text and Unicode characters.
- Prevent the same barcode from being scanned again within 1.2 seconds.
- Play a sound and vibrate when a code is detected.
- Optionally append the Enter key after every barcode.
- Hide the application window in the Windows notification area after the phone connects.
- Enter text directly on Linux with `xdotool` on X11 or `wtype`/`ydotool` on Wayland.
- Confirm delivery from the computer through a simple JSON protocol.
- Include TCP bridge and scan protocol tests.

---

# المتطلبات | Requirements

| العربية | English |
|---|---|
| Flutter SDK متوافق مع Dart SDK `^3.14.0` | Flutter SDK compatible with Dart SDK `^3.14.0` |
| هاتف Android يدعم الكاميرا واتصال Wi-Fi مشترك | An Android phone with camera support and a shared Wi-Fi connection |
| Windows أو Linux للإدخال المباشر | Windows or Linux for direct text input |
| السماح للتطبيق عبر جدار الحماية | Allow the application through the system firewall |

---

# البنية | Project Structure

```text
barcode_link/
├── lib/
│   └── main.dart                 # يختار واجهة الهاتف أو سطح المكتب
│                                  # Selects the phone or desktop interface
├── Phone_App/
│   └── lib/
│       ├── main.dart
│       └── phone_app.dart        # كاميرا الهاتف واتصاله
│                                  # Phone camera and connection
├── Desktop_App/
│   └── lib/
│       ├── desktop_app.dart      # واجهة وخادم الكمبيوتر
│       └── desktop_bridge_server.dart
├── Shared/
│   └── lib/
│       └── scan_protocol.dart    # رسائل المسح والإقرار
│                                  # Scan messages and acknowledgements
├── test/
│   └── ...                       # اختبارات البروتوكول وخادم TCP
└── pubspec.yaml
```

## الحزم المستخدمة | Dependencies

| الحزمة / Package | الاستخدام / Usage |
|---|---|
| `mobile_scanner` | قراءة الباركود من كاميرا الهاتف / Scan barcodes with the phone camera |
| `material_ui` | واجهات التطبيق / Application UI |
| `barcode_link_protocol` | بروتوكول الرسائل المشترك / Shared message protocol |
| `desktop_app` | واجهة وخادم سطح المكتب / Desktop interface and server |
| `phone_app` | واجهة الكاميرا والعميل / Camera interface and client |

---

# التثبيت والتشغيل | Installation and Running

## العربية

من مجلد المشروع، ثبّت الحزم:

```powershell
flutter pub get
```

تحقق من الأجهزة المتصلة:

```powershell
flutter devices
```

### نسخة Windows

```powershell
flutter run -d windows
```

عند التشغيل لأول مرة، قد يعرض Windows Defender Firewall طلبًا للسماح للتطبيق بالاتصال. فعّل السماح عبر **الشبكات الخاصة** فقط.

يفتح التطبيق المنفذ الافتراضي `8765` ويعرض عنوان IPv4 الذي يمكن للهاتف الاتصال به.

### نسخة Linux

نفّذ الأوامر التالية على جهاز Linux مع تثبيت Flutter ومكونات تطوير سطح المكتب لنظام Linux، بما فيها GTK 3 وCMake وNinja:

```bash
flutter config --enable-linux-desktop
flutter pub get
flutter run -d linux
```

لإنشاء نسخة إصدار:

```bash
flutter build linux --release
```

تكون ملفات التشغيل الناتجة في `build/linux/x64/release/bundle/`. لإدخال الباركود في النافذة النشطة، ثبّت الأداة المناسبة لجلسة سطح المكتب:

- X11: `xdotool`
- Wayland: `wtype`، أو `ydotool` مع إعداد الخدمة والصلاحيات حسب التوزيعة.

بعد الاتصال بالهاتف، افتح التطبيق المطلوب وضع المؤشر داخل الحقل النشط قبل المسح. لا يخفي التطبيق نافذته تلقائيًا على Linux.

يمكن تنزيل حزمة Linux من GitHub Actions: ادفع التغييرات إلى فرع `main`، أو شغّل سير العمل **Build Linux desktop** يدويًا من تبويب **Actions**. بعد نجاح التشغيل، نزّل الأثر **BarcodeLink-Linux-x64**، وفك ملف التنزيل لأخذ أداة الأرشفة داخل ملف `.tar.gz`; يوجد الملف التنفيذي `barcode_link` في مجلد `bundle`.

### البحث عن تحديث

من صفحة **عن التطبيق** اضغط **البحث عن تحديث**. إذا توفر إصدار أحدث، افتح رابط التنزيل الظاهر:

- Android: نزّل ملف APK ثم افتحه ووافق على تثبيته.
- Windows وLinux: نزّل الحزمة، أغلق التطبيق، فك الضغط وشغّل النسخة الجديدة. لا يستبدل التطبيق المكتبي نفسه أثناء تشغيله.

تُنشر الإصدارات المدعومة على GitHub Releases بواسطة سير العمل **Publish app release** عند دفع وسم مطابق لرقم الإصدار، مثل `v1.6.8` لإصدار الهاتف الحالي. يجب تحديث رقم الإصدار في ملفات المشروع قبل دفع أي وسم إصدار. التحديث التلقائي لـiOS وmacOS غير مدعوم.

### نسخة Android

وصّل الهاتف عبر USB وشغّل وضع المطور وتصحيح USB، ثم نفذ:

```powershell
flutter run -d <DEVICE_ID>
```

أو أنشئ ملف APK:

```powershell
flutter build apk --release
```

يوجد ملف APK الناتج في `build/app/outputs/flutter-apk/app-release.apk`. سيطلب التطبيق إذن الكاميرا عند التشغيل.

## English

From the project directory, install the packages:

```powershell
flutter pub get
```

Check the connected devices:

```powershell
flutter devices
```

### Windows Build

```powershell
flutter run -d windows
```

On the first run, Windows Defender Firewall may ask to allow the application to connect. Allow it on **Private networks** only.

The application opens port `8765` by default and displays an IPv4 address for the phone to connect to.

### Linux Build

Run the following commands on Linux with Flutter and Linux desktop development dependencies installed, including GTK 3, CMake, and Ninja:

```bash
flutter config --enable-linux-desktop
flutter pub get
flutter run -d linux
```

Create a release build:

```bash
flutter build linux --release
```

The output files are placed under `build/linux/x64/release/bundle/`. To enter barcodes into the active window, install an input tool suitable for the desktop session:

- X11: `xdotool`
- Wayland: `wtype`, or `ydotool` with its service and permissions configured for the distribution.

After the phone connects, open the target application and focus the input field before scanning. The application does not hide its window automatically on Linux.

Linux builds can also be downloaded from GitHub Actions: push changes to `main`, or run the **Build Linux desktop** workflow manually from the **Actions** tab. After a successful run, download the **BarcodeLink-Linux-x64** artifact and extract the `.tar.gz` archive contained in the download. The `barcode_link` executable is located in the `bundle` directory.

### Android Build

Connect the phone by USB, enable developer mode and USB debugging, then run:

```powershell
flutter run -d <DEVICE_ID>
```

Alternatively, build an APK:

```powershell
flutter build apk --release
```

The generated APK is located at `build/app/outputs/flutter-apk/app-release.apk`. The application requests camera permission when it starts.

---

# طريقة الاستخدام | How to Use

<div dir="rtl">

## العربية

1. شغّل تطبيق الكمبيوتر على Windows وشغّل الاستقبال.
2. وصّل الهاتف والكمبيوتر بشبكة Wi-Fi واحدة.
3. افتح تطبيق الهاتف وأدخل عنوان IPv4 الظاهر في الكمبيوتر، مثل `192.168.1.10`.
4. تأكد أن المنفذ نفسه في الطرفين؛ القيمة الافتراضية هي `8765`.
5. اضغط **اتصال بالكمبيوتر**.
6. افتح البرنامج المطلوب وضع المؤشر داخل الحقل النشط.
7. وجّه كاميرا الهاتف إلى الباركود.
8. تُرسل القيمة إلى الحقل النشط ويظهر رد التأكيد.

يمكن تغيير المنفذ من تطبيق الكمبيوتر والهاتف بشرط أن يكون المنفذ نفسه في كلا التطبيقين.

</div>

## English

1. Start the computer application on Windows and begin receiving connections.
2. Connect the phone and computer to the same Wi-Fi network.
3. Open the phone application and enter the IPv4 address shown on the computer, for example `192.168.1.10`.
4. Make sure both sides use the same port; the default is `8765`.
5. Press **Connect to Computer**.
6. Open the target application and focus the input field.
7. Point the phone camera at the barcode.
8. The value is sent to the active field and a confirmation is shown.

The port can be changed in both applications, as long as both sides use the same port.

---

# إعدادات الاستخدام | Usage Settings

## العربية

### إرسال Enter بعد كل قراءة

فعّل خيار **إرسال Enter بعد كل باركود** في تطبيق الكمبيوتر عندما يجب الانتقال تلقائيًا بعد كل مسح.

### إخفاء نافذة Windows

عند اتصال الهاتف بنجاح، يُخفى التطبيق إلى منطقة إشعارات Windows حتى لا تغطي نافذته البرنامج المستهدف.

لإظهار التطبيق مجددًا:

- اضغط على أيقونة التطبيق في شريط مهام النظام.
- أو انقر بزر الماوس الأيمن واختر **فتح التطبيق**.

## English

### Send Enter After Every Scan

Enable **Send Enter after every barcode** in the computer application when the target field should advance automatically after each scan.

### Hide the Windows Window

After a successful phone connection, the application moves to the Windows notification area so its window does not cover the target application.

To show the application again:

- Click the application icon in the system tray.
- Or right-click it and select **Open application**.

---

# بروتوكول الاتصال | Connection Protocol

<div dir="rtl">

## العربية

يُستخدم اتصال TCP عبر IPv4 والمنفذ القابل للتخصيص. يرسل الطرفان رسائل JSON نصية تنتهي بسطر جديد.

</div>

## English

The application uses a TCP connection over IPv4 on a configurable port. Both sides exchange newline-terminated JSON text messages.

## رسالة المسح | Scan Message

```json
{"type":"scan","value":"ITEM-042"}
```

## رد الاستلام | Acknowledgement

```json
{"ok":true}
```

<div dir="rtl">

الحد الأقصى لطول قيمة الباركود هو `4096` حرفًا. تُرفض القيم الفارغة والرسائل غير الصالحة، ويُعاد الرد بـ `{"ok":false}` عند فشل الإدخال.

</div>

The maximum barcode value length is `4096` characters. Empty values and invalid messages are rejected, and input failures return `{"ok":false}`.

---

# الاختبارات والتحليل | Tests and Analysis

## العربية

تشغيل الاختبارات:

```powershell
flutter test
```

تشغيل محلل Dart وFlutter:

```powershell
flutter analyze
```

الاختبارات الحالية تغطي:

- ترميز وفك ترميز رسائل المسح والإقرار.
- رفض القيم الفارغة والرسائل غير الصالحة والقيم الطويلة.
- استقبال الباركود عبر خادم TCP وإرسال الإقرار بنجاح.

## English

Run the tests:

```powershell
flutter test
```

Run the Dart and Flutter analyzer:

```powershell
flutter analyze
```

The current tests cover:

- Encoding and decoding scan and acknowledgement messages.
- Rejecting empty values, invalid messages, and values that exceed the limit.
- Receiving barcodes through the TCP server and sending a successful acknowledgement.

---

# استكشاف الأخطاء | Troubleshooting

## لا يظهر عنوان IP على الكمبيوتر | No IP Address Appears on the Computer

<div dir="rtl">

- تأكد من اتصال الكمبيوتر بشبكة Wi-Fi نشطة.
- استخدم عنوانًا من فئة الشبكة المحلية، مثل `192.168.x.x`.
- تجنب عنوان VPN أو عنوان loopback مثل `127.0.0.1`.

</div>

- Make sure the computer is connected to an active Wi-Fi network.
- Use a local-network address such as `192.168.x.x`.
- Avoid VPN addresses and loopback addresses such as `127.0.0.1`.

## يفشل الهاتف في الاتصال | The Phone Cannot Connect

<div dir="rtl">

- تحقق أن الهاتف والكمبيوتر على الشبكة نفسها.
- استخدم المنفذ نفسه في الطرفين.
- تأكد أن المنفذ يسمح به جدار حماية Windows للشبكة الخاصة.
- أعد تشغيل خادم الاستقبال من تطبيق الكمبيوتر.

</div>

- Check that the phone and computer are on the same network.
- Use the same port on both sides.
- Allow the port through the Windows Firewall for the private network.
- Restart the receiving server from the computer application.

## لا تُكتب القيمة في النافذة النشطة | The Value Is Not Typed into the Active Window

<div dir="rtl">

- ضع المؤشر في الحقل المطلوب قبل المسح.
- على Linux وX11، تأكد من تثبيت `xdotool`. وفي Wayland، جرّب `wtype` أو أعد إعداد `ydotool` وخدمته وفقًا لتوزيعتك.
- قد لا تسمح بعض جلسات Wayland بحقن الإدخال في نوافذ أخرى؛ يعتمد ذلك على compositor وإعداداته.
- على Windows، أعِد إظهار نافذة التطبيق من شريط المهام واختبر الإدخال يدويًا في الحقل المستهدف.

</div>

- Focus the target input field before scanning.
- On Linux with X11, make sure `xdotool` is installed. On Wayland, try `wtype` or configure `ydotool` and its service for the distribution.
- Some Wayland sessions do not allow input injection into other windows; this depends on the compositor and its configuration.
- On Windows, restore the application from the system tray and test manual typing in the target field.

## لا تعمل الكاميرا | The Camera Does Not Work

<div dir="rtl">

- اسمح لتطبيق Android باستخدام الكاميرا.
- أغلق التطبيقات الأخرى التي تستخدم الكاميرا.
- تأكد أن الهاتف يدعم كاميرا وأن البرنامج المساعد يستطيع الوصول إليها.

</div>

- Grant camera permission to the Android application.
- Close other applications that are using the camera.
- Verify that the phone has a working camera and that the plugin can access it.

---

# حدود المشروع | Project Limitations

<div dir="rtl">

- يتطلب الإدخال المباشر على Linux تثبيت أداة إدخال متوافقة، ودعم Wayland يختلف حسب بيئة سطح المكتب.
- الاتصالات مدعومة عبر TCP داخل الشبكة المحلية.
- لا يوجد تشفير مخصص للرسائل؛ استخدم شبكات موثوقة أو خاصة.
- Bluetooth وUSB غير مدعومين حاليًا.

</div>

- Direct input on Linux requires a compatible input tool, and Wayland support varies by desktop environment.
- Connections are supported over TCP within the local network.
- Messages have no custom encryption; use trusted or private networks.
- Bluetooth and USB connections are not currently supported.
