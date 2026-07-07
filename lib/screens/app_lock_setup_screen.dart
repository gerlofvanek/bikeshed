import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../services/app_lock.dart';
import '../theme.dart';
import '../widgets/lock_backgrounds.dart';
import '../widgets/lock_canvas.dart';

enum _Step { background, number, place, confirm }

class AppLockSetupScreen extends StatefulWidget {
  const AppLockSetupScreen({super.key});

  @override
  State<AppLockSetupScreen> createState() => _AppLockSetupScreenState();
}

class _AppLockSetupScreenState extends State<AppLockSetupScreen>
    with PortraitOnly<AppLockSetupScreen> {
  final _random = Random.secure();
  final _pan = ValueNotifier(Offset.zero);

  _Step _step = _Step.background;
  late int _patternSeed;
  String? _imagePath;

  String? _pickedImage;

  int _challengeSeed = LockGrid.newSeed();

  /// The digit is the secret; the cell is only which copy is being dragged.
  int? _chosenDigit;
  int? _chosenCell;
  Offset? _target;

  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = context.read<AppLock>().config;
    _patternSeed = existing is PictureLockConfig
        ? existing.patternSeed
        : LockPattern.seeds.first;
    _imagePath = existing is PictureLockConfig ? existing.imagePath : null;
  }

  @override
  void dispose() {
    final picked = _pickedImage;
    if (picked != null && (!_saved || _imagePath != picked)) {
      AppLock.deleteImage(picked);
    }
    _pan.dispose();
    super.dispose();
  }

  Offset get _randomPan => Offset(_random.nextDouble(), _random.nextDouble());

  Future<void> _pickPhoto() async {
    final lock = context.read<AppLock>();
    lock.suspendAutoLock();
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 88,
      );
      if (picked == null) return;
      final directory = await getApplicationDocumentsDirectory();
      // Flutter caches decoded images by path, so each copy needs a new name.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final destination = File('${directory.path}/lock_bg_$stamp.jpg');
      await destination.writeAsBytes(await picked.readAsBytes());
      final previous = _pickedImage;
      if (!mounted) return;
      setState(() {
        _imagePath = destination.path;
        _pickedImage = destination.path;
        _error = null;
      });
      if (previous != null) await AppLock.deleteImage(previous);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not read that photo.');
    } finally {
      lock.resumeAutoLock();
    }
  }

  void _chooseNumber() {
    _pan.value = Offset.zero;
    setState(() {
      _step = _Step.number;
      _challengeSeed = LockGrid.newSeed();
      _chosenCell = null;
      _chosenDigit = null;
    });
  }

  void _place(LockLayout layout) {
    final at = layout.positionOf(_chosenCell!);
    final pan = _pan.value;
    _target = Offset(
      LockGrid.frac(at.dx + pan.dx),
      LockGrid.frac(at.dy + pan.dy),
    );
    _pan.value = _randomPan;
    setState(() {
      _step = _Step.confirm;
      _challengeSeed = LockGrid.newSeed();
      _chosenCell = null;
      _error = null;
    });
  }

  Future<void> _confirm(Size area) async {
    final config = PictureLockConfig(
      digit: _chosenDigit!,
      target: _target!,
      patternSeed: _patternSeed,
      imagePath: _imagePath,
    );
    final attempt = LockAttempt(seed: _challengeSeed, pan: _pan.value);
    if (!config.matches(attempt, area)) {
      _pan.value = _randomPan;
      setState(() {
        _error = 'Not the same spot. Try again, or go back and pick an '
            'easier landmark.';
        _challengeSeed = LockGrid.newSeed();
      });
      return;
    }

    setState(() => _busy = true);
    final stored = await context.read<AppLock>().save(config);
    if (!mounted) return;
    if (!stored) {
      setState(() {
        _busy = false;
        _error = 'This device\'s keystore refused to store the combination, '
            'so the lock has been left off.';
      });
      return;
    }
    _saved = true;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Both lock screens must measure the same area.
          final area = constraints.biggest;
          final layout = LockLayout(area, _challengeSeed);
          final numbers = LockGrid.scatter(_challengeSeed, layout.count);
          return Stack(
            fit: StackFit.expand,
            children: [
              LockCanvas(
                layout: layout,
                numbers: numbers,
                pan: _pan,
                patternSeed: _patternSeed,
                imagePath: _imagePath,
                circledCell: _chosenCell,
                draggable: _step == _Step.place || _step == _Step.confirm,
                onDragEnd: _step == _Step.confirm && !_busy
                    ? () => _confirm(layout.area)
                    : null,
                onTapCell: _step == _Step.number
                    ? (cell) => setState(() {
                          _chosenCell = cell;
                          _chosenDigit = numbers[cell];
                        })
                    : null,
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    color: Colors.white,
                    style: IconButton.styleFrom(
                        backgroundColor: const Color(0x99111827)),
                    onPressed: _busy ? null : () => Navigator.pop(context),
                  ),
                ),
              ),
              LockPanel(children: _panelChildren(layout)),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _panelChildren(LockLayout layout) {
    switch (_step) {
      case _Step.background:
        return [
          LockPanel.title('Pick a picture'),
          _hint('Anything with landmarks you will recognise. It is not the '
              'secret — where you put your number on it is.'),
          const SizedBox(height: 12),
          _backgroundChooser(),
          if (_error != null) _errorText(),
          const SizedBox(height: 12),
          LockPanel.button('Next', _chooseNumber),
        ];

      case _Step.number:
        return [
          LockPanel.title('Choose your number'),
          _hint(_chosenDigit == null
              ? 'Tap one of the numbers. The scatter is different every time, '
                  'so it is the number itself you have to remember.'
              : '$_chosenDigit is yours. Every $_chosenDigit on the screen '
                  'counts, so at the lock screen you drag whichever one is '
                  'nearest.'),
          const SizedBox(height: 12),
          LockPanel.button('Next',
              _chosenCell == null
                  ? null
                  : () => setState(() => _step = _Step.place)),
          _backButton(() => setState(() => _step = _Step.background)),
        ];

      case _Step.place:
        return [
          LockPanel.title('Place it'),
          _hint('Drag the ringed $_chosenDigit onto the spot you want to '
              'remember — a corner, an eye, a doorway.'),
          const SizedBox(height: 12),
          LockPanel.button('Set here', () => _place(layout)),
          _backButton(_chooseNumber),
        ];

      case _Step.confirm:
        return [
          LockPanel.title('Do it once more'),
          _hint('The numbers have been scattered again. Drag any '
              '$_chosenDigit back onto the same spot, then let go — that is '
              'how the lock screen takes it too.'),
          if (_error != null) _errorText(),
          const SizedBox(height: 12),
          _backButton(_busy ? null : _chooseNumber),
        ];
    }
  }

  Widget _backgroundChooser() {
    return SizedBox(
      height: 76,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _photoThumbnail(),
          for (final seed in LockPattern.seeds)
            _thumbnail(
              selected: _imagePath == null && _patternSeed == seed,
              onTap: () => setState(() {
                _patternSeed = seed;
                _imagePath = null;
              }),
              child: LockPattern(seed: seed),
            ),
        ],
      ),
    );
  }

  Widget _photoThumbnail() {
    final photo = _imagePath ?? _pickedImage;
    return _thumbnail(
      selected: _imagePath != null,
      onTap: _imagePath == null && photo != null
          ? () => setState(() => _imagePath = photo)
          : _pickPhoto,
      child: photo == null
          ? const Center(
              child: Icon(Icons.add_photo_alternate_outlined,
                  color: AppColors.textMuted))
          : Image.file(
              File(photo),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Center(
                  child: Icon(Icons.broken_image_outlined,
                      color: AppColors.textMuted)),
            ),
    );
  }

  Widget _thumbnail({
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 54,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(text,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
      );

  Widget _errorText() => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(_error!,
            style: const TextStyle(color: AppColors.danger, fontSize: 13)),
      );

  Widget _backButton(VoidCallback? onPressed) => TextButton(
        onPressed: onPressed,
        child: const Text('Back'),
      );
}
