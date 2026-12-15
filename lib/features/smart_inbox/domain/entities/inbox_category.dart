/// Categories used by Smart Inbox to auto-sort incoming files.
enum InboxCategory {
  pictures('Pictures', 'الصور', 'Pictures'),
  videos('Videos', 'الفيديوهات', 'Videos'),
  apks('APKs', 'التطبيقات', 'APKs'),
  documents('Documents', 'المستندات', 'Documents'),
  audio('Audio', 'الصوتيات', 'Audio'),
  archives('Archives', 'الملفات المضغوطة', 'Archives'),
  other('Other', 'أخرى', 'Other');

  const InboxCategory(this.folderName, this.labelAr, this.labelEn);

  final String folderName;
  final String labelAr;
  final String labelEn;
}
