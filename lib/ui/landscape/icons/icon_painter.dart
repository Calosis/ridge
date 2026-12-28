import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../art_cache.dart';
import 'icon_paper.dart';
import 'learning_icons.dart';
import 'paper_icons.dart';
import 'place_icons.dart';
import 'thing_icons.dart';

export 'icon_paper.dart' show IconLook;

typedef PaintIcon = void Function(IconPaper paper);

/// What is painted in place of an icon at the start of a row. Everything else
/// keeps its Phosphor icon: the marks of other companies, which nobody should
/// redraw, and plain signs such as a cross or an empty circle.
final paintedIcons = <IconData, PaintIcon>{
  // Learning
  PhosphorIconsDuotone.megaphoneSimple: paintMegaphone,
  PhosphorIconsDuotone.megaphone: paintMegaphone,
  PhosphorIconsDuotone.fileText: paintSheets,
  PhosphorIconsDuotone.files: paintSheets,
  PhosphorIconsDuotone.article: paintDocument,
  PhosphorIconsDuotone.file: paintSheet,
  PhosphorIconsDuotone.exam: paintAnswerSheet,
  PhosphorIconsRegular.exam: paintAnswerSheet,
  PhosphorIconsDuotone.chartBar: paintBars,
  PhosphorIconsDuotone.chartBarHorizontal: paintShares,
  PhosphorIconsDuotone.chatsCircle: paintTalk,
  PhosphorIconsRegular.chatsCircle: paintTalk,
  PhosphorIconsDuotone.chats: paintTalk,
  PhosphorIconsDuotone.chatCircle: paintBubble,
  PhosphorIconsDuotone.chatCircleDots: paintBubble,
  PhosphorIconsDuotone.chatCircleText: paintBubble,
  PhosphorIconsDuotone.usersThree: paintPeople,
  PhosphorIconsDuotone.user: paintPerson,
  PhosphorIconsDuotone.clipboardText: paintClipboard,
  PhosphorIconsDuotone.notePencil: paintHandIn,
  PhosphorIconsDuotone.pencilSimpleLine: paintHandIn,
  PhosphorIconsRegular.pencilSimpleLine: paintHandIn,
  PhosphorIconsDuotone.link: paintLink,
  PhosphorIconsDuotone.fileImage: paintPhoto,
  PhosphorIconsDuotone.filePdf: paintPdf,
  PhosphorIconsRegular.filePdf: paintPdf,
  PhosphorIconsDuotone.fileDoc: paintDocument,
  PhosphorIconsDuotone.fileXls: paintTable,
  PhosphorIconsDuotone.fileCsv: paintTable,
  PhosphorIconsDuotone.filePpt: paintSlides,
  PhosphorIconsDuotone.fileZip: paintZip,
  PhosphorIconsDuotone.fileCode: paintCode,
  PhosphorIconsRegular.chalkboardTeacher: paintBoard,

  // Days
  PhosphorIconsDuotone.calendarBlank: paintCalendar,
  PhosphorIconsRegular.calendarBlank: paintCalendar,
  PhosphorIconsDuotone.calendarDots: (p) => paintCalendar(p, DayMark.days),
  PhosphorIconsDuotone.calendarCheck: (p) => paintCalendar(p, DayMark.tick),
  PhosphorIconsFill.calendarCheck: (p) => paintCalendar(p, DayMark.tick),
  PhosphorIconsDuotone.calendarX: (p) => paintCalendar(p, DayMark.cross),
  PhosphorIconsDuotone.calendarStar: (p) => paintCalendar(p, DayMark.star),
  PhosphorIconsDuotone.calendarPlus: (p) => paintCalendar(p, DayMark.plus),
  PhosphorIconsRegular.calendarPlus: (p) => paintCalendar(p, DayMark.plus),
  PhosphorIconsDuotone.confetti: paintConfetti,
  PhosphorIconsDuotone.clock: paintClock,
  PhosphorIconsRegular.clock: paintClock,
  PhosphorIconsDuotone.clockCounterClockwise: paintClockBack,
  PhosphorIconsDuotone.clockCountdown: paintTimer,
  PhosphorIconsDuotone.timer: paintTimer,
  PhosphorIconsDuotone.hourglass: paintHourglass,
  PhosphorIconsDuotone.hourglassMedium: paintHourglass,
  PhosphorIconsDuotone.moonStars: paintMoon,

  // Paper
  PhosphorIconsDuotone.envelopeSimple: paintEnvelope,
  PhosphorIconsDuotone.envelopeOpen: paintOpenEnvelope,
  PhosphorIconsDuotone.scroll: paintScroll,
  PhosphorIconsDuotone.certificate: paintCertificate,
  PhosphorIconsDuotone.receipt: paintReceipt,
  PhosphorIconsDuotone.newspaper: paintNewspaper,
  PhosphorIconsDuotone.browser: paintBrowser,
  PhosphorIconsDuotone.listChecks: paintChecklist,
  PhosphorIconsDuotone.listBullets: paintList,
  PhosphorIconsDuotone.bookmarkSimple: paintBookmark,
  PhosphorIconsDuotone.notebook: paintNotebook,
  PhosphorIconsDuotone.bookOpen: paintOpenBook,
  PhosphorIconsRegular.bookOpen: paintOpenBook,
  PhosphorIconsDuotone.bookOpenText: paintOpenBook,
  PhosphorIconsDuotone.books: paintBooks,
  PhosphorIconsDuotone.paperclip: paintPaperclip,
  PhosphorIconsRegular.signature: paintSignature,
  PhosphorIconsDuotone.penNib: paintNib,
  PhosphorIconsRegular.quotes: paintQuote,
  PhosphorIconsDuotone.copy: paintCopy,
  PhosphorIconsDuotone.ticket: paintTicket,
  PhosphorIconsDuotone.hash: paintHash,
  PhosphorIconsDuotone.identificationBadge: paintBadge,
  PhosphorIconsDuotone.identificationCard: paintIdCard,
  PhosphorIconsFill.identificationCard: paintIdCard,

  // Places and ways
  PhosphorIconsDuotone.mapPin: paintPin,
  PhosphorIconsRegular.mapPin: paintPin,
  PhosphorIconsDuotone.mapTrifold: paintMap,
  PhosphorIconsDuotone.path: paintRoute,
  PhosphorIconsDuotone.signpost: paintSignpost,
  PhosphorIconsDuotone.compass: paintCompass,
  PhosphorIconsDuotone.houseSimple: paintHouse,
  PhosphorIconsDuotone.house: paintHouse,
  PhosphorIconsDuotone.bank: paintBank,
  PhosphorIconsDuotone.mountains: paintMountain,
  PhosphorIconsRegular.mountains: paintMountain,
  PhosphorIconsDuotone.globe: paintGlobe,
  PhosphorIconsDuotone.globeSimple: paintGlobe,
  PhosphorIconsDuotone.flagPennant: paintFlag,
  PhosphorIconsDuotone.signOut: paintDoor,
  PhosphorIconsDuotone.storefront: paintKiosk,
  PhosphorIconsDuotone.letterCircleP: paintParking,
  PhosphorIconsDuotone.trafficCone: paintCone,
  PhosphorIconsDuotone.bus: paintBus,
  PhosphorIconsDuotone.van: paintTaxi,
  PhosphorIconsDuotone.car: paintCar,
  PhosphorIconsDuotone.train: paintTrain,
  PhosphorIconsDuotone.motorcycle: paintBicycle,
  PhosphorIconsDuotone.personSimpleWalk: paintShoe,
  PhosphorIconsRegular.personSimpleRun: paintShoe,
  PhosphorIconsDuotone.airplaneTilt: paintPlane,

  // Things
  PhosphorIconsDuotone.bell: paintBell,
  PhosphorIconsRegular.bell: paintBell,
  PhosphorIconsDuotone.bellRinging: (p) => paintBell(p, ringing: true),
  PhosphorIconsDuotone.magnifyingGlass: paintMagnifier,
  PhosphorIconsRegular.magnifyingGlass: paintMagnifier,
  PhosphorIconsDuotone.lockKey: paintLock,
  PhosphorIconsDuotone.key: paintKey,
  PhosphorIconsDuotone.password: paintPassword,
  PhosphorIconsDuotone.phone: paintPhone,
  PhosphorIconsDuotone.calculator: paintCalculator,
  PhosphorIconsDuotone.deviceMobile: paintMobile,
  PhosphorIconsRegular.deviceMobile: paintMobile,
  PhosphorIconsDuotone.desktop: paintScreen,
  PhosphorIconsDuotone.desktopTower: paintComputer,
  PhosphorIconsDuotone.printer: paintPrinter,
  PhosphorIconsDuotone.wifiHigh: paintWifi,
  PhosphorIconsDuotone.radio: paintRadio,
  PhosphorIconsDuotone.videoCamera: paintCamera,
  PhosphorIconsDuotone.wallet: paintWallet,
  PhosphorIconsDuotone.creditCard: paintBankCard,
  PhosphorIconsDuotone.handCoins: paintCoins,
  PhosphorIconsDuotone.handHeart: paintCare,
  PhosphorIconsDuotone.handWaving: paintWave,
  PhosphorIconsDuotone.briefcase: paintBriefcase,
  PhosphorIconsRegular.briefcase: paintBriefcase,
  PhosphorIconsDuotone.wrench: paintWrench,
  PhosphorIconsDuotone.palette: paintPalette,
  PhosphorIconsDuotone.pushPin: paintPushPin,
  PhosphorIconsRegular.pushPin: paintPushPin,
  PhosphorIconsDuotone.basket: paintBasket,
  PhosphorIconsDuotone.coffee: paintCoffee,
  PhosphorIconsDuotone.forkKnife: paintLunch,
  PhosphorIconsDuotone.tree: paintShade,
  PhosphorIconsDuotone.lifebuoy: paintLifebuoy,
  PhosphorIconsDuotone.volleyball: paintBall,
  PhosphorIconsDuotone.barbell: paintBarbell,
  PhosphorIconsDuotone.graduationCap: paintCap,
  PhosphorIconsDuotone.backpack: paintBackpack,
  PhosphorIconsDuotone.shieldCheck: paintShield,
  PhosphorIconsFill.shieldCheck: paintShield,
  PhosphorIconsDuotone.heartbeat: paintHeartbeat,
  PhosphorIconsDuotone.stethoscope: paintStethoscope,
  PhosphorIconsDuotone.sealCheck: paintSeal,
  PhosphorIconsDuotone.checkCircle: paintDone,
  PhosphorIconsDuotone.info: paintInfo,
  PhosphorIconsRegular.info: paintInfo,
  PhosphorIconsDuotone.question: paintQuestion,
  PhosphorIconsDuotone.minusCircle: paintMinus,
  PhosphorIconsDuotone.playCircle: paintPlay,
  PhosphorIconsDuotone.prohibit: paintProhibited,
  PhosphorIconsDuotone.cloudSlash: paintCloudSlash,
  PhosphorIconsDuotone.shuffle: paintShuffle,
  PhosphorIconsDuotone.arrowCounterClockwise: paintAgain,
  PhosphorIconsRegular.scales: paintScales,
  PhosphorIconsDuotone.squaresFour: paintSquares,
  PhosphorIconsDuotone.stack: paintStack,
  PhosphorIconsDuotone.wheelchair: paintAccess,
};

/// One painted icon, as large as its tile.
class IconPainter extends CustomPainter {
  const IconPainter(this.icon, this.look);

  final IconData icon;
  final IconLook look;

  static bool paints(IconData icon) => paintedIcons.containsKey(icon);

  /// Enough for a long page and the one before it, in all their colours.
  static final _cache = PictureCache<(PaintIcon, IconLook)>(256);

  @override
  void paint(Canvas canvas, Size size) {
    final painting = paintedIcons[icon]!;
    canvas
      ..scale(size.width / SubjectPaper.side)
      ..drawPicture(
        _cache.of((
          painting,
          look,
        ), (canvas) => painting(IconPaper(canvas, look))),
      );
  }

  @override
  bool shouldRepaint(IconPainter old) => old.icon != icon || old.look != look;
}
