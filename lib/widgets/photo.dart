import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../theme.dart';
import 'common.dart';
import 'motion.dart';
import 'tool.dart';

enum PhotoUse { translate, receipt }

/// Asks for a new photo or a picture from the phone. Null when the user backs
/// out.
Future<String?> choosePhoto(BuildContext context, PhotoUse use) async {
  final app = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  FocusManager.instance.primaryFocus?.unfocus();
  final camera = await showSheet<bool>(
    context,
    (context) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(switch (use) {
            PhotoUse.translate => 'Translate a photo',
            PhotoUse.receipt => 'Scan a receipt',
          }, style: sheetTitleStyle),
        ),
        for (final (value, icon, label) in const [
          (true, Icons.photo_camera_outlined, 'Take a photo'),
          (false, Icons.photo_library_outlined, 'Choose a picture'),
        ])
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: Icon(icon),
            title: Text(label),
            onTap: () => Navigator.pop(context, value),
          ),
      ],
    ),
  );
  if (camera == null) return null;
  app.photoUse = use.name;
  try {
    return await app.photos.pick(camera: camera);
  } catch (e) {
    debugPrint('Could not get a photo: $e');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            camera ? "Couldn't open the camera" : "Couldn't open your pictures",
          ),
        ),
      );
    return null;
  } finally {
    app.photoUse = null;
  }
}

/// A page on top of the others, with a button to go back.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.tool,
    this.beside,
    required this.children,
  });
  final String title;
  final Tool tool;
  final Widget? beside;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: tintFor(context, tool.color),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) => Padding(
                padding: pageInset(
                  context,
                  box.maxWidth,
                ).copyWith(top: 10, bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: Pressable(
                    depth: .92,
                    child: IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.maybePop(context),
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(52),
                        backgroundColor: cs.surfaceContainer,
                        foregroundColor: cs.onSurface,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: PageBody(
                title: title,
                tool: tool,
                compact: true,
                beside: beside,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A photo as wide as the page, which opens full screen when tapped.
/// [overlay] is drawn over it, in the photo's own pixels.
class PhotoCard extends StatelessWidget {
  const PhotoCard(this.image, {super.key, required this.label, this.overlay});
  final ui.Image image;
  final String label;
  final CustomPainter? overlay;

  Widget _picture() => AspectRatio(
    aspectRatio: image.width / image.height,
    child: FittedBox(
      child: SizedBox(
        width: image.width.toDouble(),
        height: image.height.toDouble(),
        child: CustomPaint(
          foregroundPainter: overlay,
          child: RawImage(image: image, filterQuality: FilterQuality.medium),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    image: true,
    button: true,
    child: Pressable(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: GestureDetector(
          onTap: () => Navigator.push(
            context,
            PageRouteBuilder<void>(
              opaque: false,
              barrierColor: Colors.black,
              transitionDuration: quick,
              reverseTransitionDuration: quick,
              transitionsBuilder: (_, a, _, child) =>
                  FadeTransition(opacity: a, child: child),
              pageBuilder: (context, _, _) => _FullScreen(_picture()),
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .6,
            ),
            child: ColoredBox(
              color: Colors.black12,
              child: Center(heightFactor: 1, child: _picture()),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FullScreen extends StatelessWidget {
  const _FullScreen(this.picture);
  final Widget picture;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black,
    child: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(maxScale: 8, child: Center(child: picture)),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(52),
                backgroundColor: const Color(0xFF34312C),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shown while a photo is being read.
class Reading extends StatelessWidget {
  const Reading({super.key, this.what = 'Reading the photo'});
  final String what;

  @override
  Widget build(BuildContext context) => Panel(
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(what, style: cardTitleStyle)),
      ],
    ),
  );
}
