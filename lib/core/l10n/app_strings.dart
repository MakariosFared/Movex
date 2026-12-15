import 'dart:math' as math;

enum AppLocale { ar, en }

/// Bilingual AR/EN string dictionary and formatting helpers for Movex.
class AppStrings {
  const AppStrings(this.locale);

  final AppLocale locale;

  bool get isArabic => locale == AppLocale.ar;

  String t(String ar, String en) => isArabic ? ar : en;

  /// Wraps LTR values (IPs, URLs, versions, speeds) so they never flip in RTL text.
  static String ltr(String value) => '\u200E$value\u200E';

  static String formatBytes(int bytes) {
    if (bytes <= 0) return ltr('0 B');
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    final exp = (math.log(bytes) / math.log(1024))
        .floor()
        .clamp(0, units.length - 1);
    final value = bytes / math.pow(1024, exp);
    final formatted =
        exp == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
    return ltr('$formatted ${units[exp]}');
  }

  static String formatSpeed(double bytesPerSec) {
    if (bytesPerSec <= 0) return ltr('0 B/s');
    return ltr(
      '${formatBytes(bytesPerSec.round()).replaceAll('\u200E', '')}/s',
    );
  }

  // 4-tab Navigation
  String get navSend => t('إرسال', 'Send');
  String get navPortal => t('الويب', 'Web');
  String get navLibrary => t('المكتبة', 'Library');
  String get navInbox => t('الوارد', 'Inbox');

  // Legacy aliases kept for compatibility
  String get navNearby => navSend;
  String get navApps => t('التطبيقات', 'Apps');
  String get navGallery => t('الصور', 'Photos');

  // Common
  String get onlineServer => t('متصل', 'Online');
  String get offlineServer => t('غير متصل', 'Offline');
  String get retry => t('إعادة المحاولة', 'Retry');
  String get cancel => t('إلغاء', 'Cancel');
  String get close => t('إغلاق', 'Close');
  String get save => t('حفظ', 'Save');
  String get delete => t('حذف', 'Delete');
  String get open => t('فتح', 'Open');
  String get refresh => t('تحديث', 'Refresh');
  String get settings => t('الإعدادات', 'Settings');
  String get copied => t('تم النسخ', 'Copied');

  // Send & Nearby
  String get radarTitle => t('الأجهزة القريبة', 'Nearby devices');
  String get radarSubtitle => t(
        'على نفس شبكة الواي فاي',
        'On the same Wi-Fi network',
      );
  String get pickFiles => t('ملفات', 'Files');
  String get pickPhotos => t('صور', 'Photos');
  String get pickApps => t('تطبيقات', 'Apps');
  String get chooseFilesCta => t('اختر ملفات للإرسال', 'Choose files to send');
  String get addManualPeer => t('إضافة بـ IP', 'Connect via IP');
  String get manualIpTitle => t('الاتصال بجهاز يدوياً', 'Connect manually');
  String get ipAddress => t('عنوان الـ IP', 'IP address');
  String get portLabel => t('المنفذ', 'Port');
  String get connect => t('اتصال', 'Connect');
  String get noPeersTitle => t('لا توجد أجهزة ظاهرة', 'No devices nearby');
  String get noPeersSubtitle => t(
        'افتح Movex على الجهاز الآخر أو امسح رمز الويب',
        'Open Movex on the other device or scan the web code',
      );
  String get sendFiles => t('إرسال ملفات', 'Send files');
  String get pullGallery => t('سحب صور', 'Pull photos');
  String get pullApps => t('سحب تطبيقات', 'Pull apps');
  String get trustDevice => t('موثوق', 'Trusted');
  String get markTrusted => t('تعيين كموثوق', 'Trust device');
  String get untrustDevice => t('إلغاء الثقة', 'Remove trust');
  String get activeTransfers => t('النشاط', 'Activity');
  String get clearFinished => t('مسح المكتملة', 'Clear finished');
  String get pause => t('إيقاف', 'Pause');
  String get resume => t('استكمال', 'Resume');
  String get incomingTransferTitle => t('ملف وارد', 'Incoming file');
  String get accept => t('قبول', 'Accept');
  String get acceptAndTrust => t('قبول والوثوق بالجهاز', 'Accept and trust');
  String get decline => t('رفض', 'Decline');
  String get chooseTargetDevice => t('اختر الجهاز المستلم', 'Choose recipient');
  String get scanToConnect => t('امسح للاتصال من المتصفح', 'Scan to open in browser');

  // Web Portal
  String get portalTitle => t('بوابة الويب', 'Web portal');
  String get portalSubtitle => t(
        'افتح الرابط من أي متصفح لنقل الملفات بدون تثبيت',
        'Open the link in any browser without installing the app',
      );
  String get portalEnabled => t('تشغيل بوابة الويب', 'Enable web portal');
  String get pinProtection => t('حماية برمز PIN', 'Require 4 digit PIN');
  String get regeneratePin => t('تغيير الرمز', 'New PIN');
  String get sharedFilesTitle => t('ملفات مشاركة للتحميل', 'Shared for download');
  String get shareToPortal => t('إضافة ملفات', 'Add files');
  String get noSharedFiles => t(
        'لا توجد ملفات مشاركة بعد',
        'No shared files yet',
      );

  // Library (Photos & Apps)
  String get libraryTitle => t('المكتبة', 'Library');
  String get appsTitle => t('التطبيقات', 'Apps');
  String get searchApps => t('ابحث عن تطبيق...', 'Search apps...');
  String get showSystemApps => t('النظام', 'System');
  String get splitApkBadge => 'SPLIT';
  String get singleApkBadge => 'APK';
  String get sendSelectedApps => t('إرسال المحدد', 'Send selected');
  String get exportToPortal => t('مشاركة على الويب', 'Share to web');
  String get pushApkToAndroid => t('إرسال APK لأندرويد', 'Push APK to Android');
  String get desktopAppsNote => t(
        'اسحب تطبيقات موبايلك المتصل أو أرسل ملفات APK إليه',
        'Pull apps from a connected Android phone or push APK files to it',
      );
  String get noAppsFound => t('لا توجد تطبيقات مطابقة', 'No matching apps');

  // Gallery & Smart Compress
  String get galleryTitle => t('الصور', 'Photos');
  String get localGallery => t('هذا الجهاز', 'This device');
  String get peerGallery => t('جهاز متصل', 'Connected device');
  String get compressOriginal => t('أصلي', 'Original');
  String get compressBalanced => t('متوازن', 'Balanced');
  String get compressCompact => t('مضغوط', 'Compact');
  String get sendCompressed => t('إرسال المحدد', 'Send selected');
  String get pullSelected => t('سحب المحدد', 'Pull selected');
  String get noPhotosTitle => t('لا توجد صور', 'No photos found');
  String get noPhotosSubtitle => t(
        'أضف مجلد صور أو تأكد من صلاحية الوصول للوسائط',
        'Add a folder or verify media permissions',
      );

  // Smart Inbox
  String get inboxTitle => t('الوارد', 'Inbox');
  String get autoSortLabel => t('فرز تلقائي حسب النوع', 'Auto sort by type');
  String get allCategories => t('الكل', 'All');
  String get noInboxTitle => t('لا توجد ملفات مستلمة', 'Inbox is empty');
  String get noInboxSubtitle => t(
        'الملفات المستلمة ستظهر هنا مرتبة تلقائياً',
        'Received files appear here automatically',
      );
  String get installApk => t('تثبيت', 'Install');
  String get confirmDeleteTitle => t('حذف الملف', 'Delete file');
  String get confirmDeleteBody => t(
        'سيتم حذف هذا الملف نهائياً من الجهاز.',
        'This file will be permanently removed from disk.',
      );

  // Settings & Trusted
  String get appearanceLabel => t('المظهر واللغة', 'Appearance and language');
  String get darkModeLabel => t('الوضع الداكن', 'Dark');
  String get lightModeLabel => t('الوضع الفاتح', 'Light');
  String get languageLabel => t('اللغة', 'Language');
  String get deviceIdentityLabel => t('هوية الجهاز', 'Device identity');
  String get deviceNameLabel => t('اسم الجهاز', 'Device name');
  String get fingerprintLabel => t('البصمة الأمنية', 'Security ID');
  String get storageLabel => t('التخزين', 'Storage');
  String get inboxFolderLabel => t('مجلد الحفظ', 'Save folder');
  String get changeFolder => t('تغيير المجلد', 'Change folder');
  String get trustedDevicesTitle => t('الأجهزة الموثوقة', 'Trusted devices');
  String get noTrustedDevices => t('لا توجد أجهزة موثوقة', 'No trusted devices');

  // App Updates
  String get updatesTitle => t('التحديثات', 'Updates');
  String get currentVersionLabel => t('الإصدار الحالي', 'Current version');
  String get checkForUpdates => t('التحقق من التحديثات', 'Check for updates');
  String get checkingUpdates => t('جاري الفحص...', 'Checking...');
  String get upToDateMessage => t('أنت تستخدم أحدث إصدار من Movex', 'You are on the latest version');
  String get updateAvailableTitle => t('تحديث جديد متاح', 'Update available');
  String get updateNow => t('تحديث الآن', 'Update now');
  String get downloadUpdate => t('تحميل التحديث', 'Download update');
  String get downloadingUpdate => t('جاري تحميل التحديث...', 'Downloading update...');
  String get later => t('لاحقاً', 'Later');
  String get skipVersion => t('تجاهل هذا الإصدار', 'Skip version');
  String get updateDownloadFailed => t(
        'تعذر تحميل التحديث، يمكنك التحميل من GitHub',
        'Download failed. You can download from GitHub.',
      );

  // Transfer status labels
  String get statusCompleted => t('مكتمل', 'Completed');
  String get statusPaused => t('متوقف مؤقتاً', 'Paused');
  String get statusCancelled => t('تم الإلغاء', 'Cancelled');
  String get statusFailed => t('فشل', 'Failed');
  String get transferCancelledNotice => t('تم إلغاء النقل', 'Transfer cancelled');
}
