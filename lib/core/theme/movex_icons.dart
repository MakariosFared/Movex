import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Central semantic icon registry backed by CupertinoIcons and Material Icons.
/// Avoids third-party `IconData` subclasses disallowed in Flutter 3.50+ (`@RecordUse` final class).
abstract final class MovexIcons {
  static const IconData send = CupertinoIcons.paperplane;
  static const IconData sendFill = CupertinoIcons.paperplane_fill;
  static const IconData qr = CupertinoIcons.qrcode;
  static const IconData library = CupertinoIcons.square_grid_2x2;
  static const IconData libraryFill = CupertinoIcons.square_grid_2x2_fill;
  static const IconData inbox = CupertinoIcons.tray;
  static const IconData inboxFill = CupertinoIcons.tray_fill;
  static const IconData settings = CupertinoIcons.gear;

  static const IconData copy = CupertinoIcons.doc_on_doc;
  static const IconData refresh = CupertinoIcons.refresh;
  static const IconData uploadFile = CupertinoIcons.arrow_up_doc;
  static const IconData download = CupertinoIcons.arrow_down_to_line;
  static const IconData photos = CupertinoIcons.photo_on_rectangle;
  static const IconData photo = CupertinoIcons.photo;
  static const IconData video = CupertinoIcons.film;
  static const IconData audio = CupertinoIcons.music_note;
  static const IconData document = CupertinoIcons.doc_text;
  static const IconData archive = CupertinoIcons.archivebox;
  static const IconData file = CupertinoIcons.doc;
  static const IconData filePlus = CupertinoIcons.plus_square;
  static const IconData folderOpen = CupertinoIcons.folder_open;
  static const IconData folderPlus = CupertinoIcons.folder_badge_plus;

  static const IconData search = CupertinoIcons.search;
  static const IconData trash = CupertinoIcons.trash;
  static const IconData openExternal = CupertinoIcons.arrow_up_right_square;
  static const IconData arrowUp = CupertinoIcons.arrow_up;
  static const IconData arrowDown = CupertinoIcons.arrow_down;
  static const IconData arrowsSwap = CupertinoIcons.arrow_left_right;
  static const IconData pause = CupertinoIcons.pause;
  static const IconData play = CupertinoIcons.play;
  static const IconData close = CupertinoIcons.xmark;
  static const IconData check = CupertinoIcons.checkmark;

  static const IconData verified = CupertinoIcons.checkmark_seal;
  static const IconData verifiedFill = CupertinoIcons.checkmark_seal_fill;
  static const IconData more = CupertinoIcons.ellipsis;

  static const IconData phone = CupertinoIcons.device_phone_portrait;
  static const IconData laptop = CupertinoIcons.device_laptop;
  static const IconData devices = CupertinoIcons.desktopcomputer;
  static const IconData wifiOff = CupertinoIcons.wifi_slash;
  static const IconData radar = CupertinoIcons.antenna_radiowaves_left_right;
  static const IconData warning = CupertinoIcons.exclamationmark_circle;
  static const IconData imageBroken = CupertinoIcons.photo;
  static const IconData fingerprint = Icons.fingerprint_rounded;
  static const IconData plus = CupertinoIcons.plus;
  static const IconData android = Icons.android_rounded;
}
