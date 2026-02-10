import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

late List<CameraDescription> _cameras;
TextRecognitionScript currentScript = TextRecognitionScript.latin;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    _cameras = await availableCameras();
  } catch (e) {
    _cameras = [];
  }
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: TextSniper()));
}

class TextSniper extends StatefulWidget {
  const TextSniper({super.key});
  @override
  State<TextSniper> createState() => _TextSniperState();
}

class _TextSniperState extends State<TextSniper> {
  String scannedText = "Select Language & Snipe!";
  List<String> history = [];
  final FlutterTts flutterTts = FlutterTts();
  bool isSpeaking = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _setupTts();
  }

  void _setupTts() {
    flutterTts.setStartHandler(() => setState(() => isSpeaking = true));
    flutterTts.setCompletionHandler(() => setState(() => isSpeaking = false));
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => history = prefs.getStringList('scan_history') ?? []);
  }

  Future<void> _updateTtsLanguage(TextRecognitionScript script) async {
    String lang = "en-US";
    if (script == TextRecognitionScript.devanagiri) lang = "hi-IN";
    if (script == TextRecognitionScript.chinese) lang = "zh-CN";
    if (script == TextRecognitionScript.japanese) lang = "ja-JP";
    if (script == TextRecognitionScript.korean) lang = "ko-KR";
    await flutterTts.setLanguage(lang);
  }

  Widget _buildMagicChips() {
    List<Widget> chips = [];
    final emailRegex = RegExp(r"[\w-\.]+@([\w-]+\.)+[\w-]{2,4}");
    final urlRegex = RegExp(r"https?://[^\s]+");
    final phoneRegex = RegExp(r"(\+?\d{1,3}[- ]?)?\d{10}");

    if (emailRegex.hasMatch(scannedText)) {
      chips.add(ActionChip(
        avatar: const Icon(Icons.email, size: 16),
        label: const Text("Email"),
        onPressed: () => _showActionDialog(emailRegex.stringMatch(scannedText)!, "Email"),
      ));
    }
    if (urlRegex.hasMatch(scannedText)) {
      chips.add(ActionChip(
        avatar: const Icon(Icons.link, size: 16),
        label: const Text("Link"),
        onPressed: () => _showActionDialog(urlRegex.stringMatch(scannedText)!, "Link"),
      ));
    }
    if (phoneRegex.hasMatch(scannedText)) {
      chips.add(ActionChip(
        avatar: const Icon(Icons.phone, size: 16),
        label: const Text("Call"),
        onPressed: () => _showActionDialog(phoneRegex.stringMatch(scannedText)!, "Call"),
      ));
    }
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Wrap(spacing: 8, children: chips));
  }

  List<TextSpan> _parseText(String text) {
    final List<TextSpan> spans = [];
    // Fixed Regex: Using groups 1, 2, and 3 instead of named groups for stability
    final RegExp combinedRegex = RegExp(
      r"(https?://[^\s]+)|([\w-\.]+@([\w-]+\.)+[\w-]{2,4})|((\+?\d{1,3}[- ]?)?\d{10})",
      caseSensitive: false,
    );

    int lastMatchEnd = 0;
    for (final Match match in combinedRegex.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(text: text.substring(lastMatchEnd, match.start)));
      }

      final String matchText = match.group(0)!;
      final bool isUrl = match.group(1) != null;
      final bool isEmail = match.group(2) != null;
      final bool isPhone = match.group(4) != null;

      spans.add(
        TextSpan(
          text: matchText,
          style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, decoration: TextDecoration.underline),
          recognizer: TapGestureRecognizer()
            ..onTap = () => _showActionDialog(matchText, isEmail ? "Email" : isPhone ? "Call" : "Link"),
        ),
      );
      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastMatchEnd)));
    }
    return spans;
  }

  void _showActionDialog(String data, String type) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("$type Action"),
        content: Text("Proceed with: $data?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          if (type == "Call")
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await _saveToContacts(data);
              },
              child: const Text("Save Contact"),
            ),
          ElevatedButton(
            onPressed: () {
              String urlString = type == "Email" ? "mailto:$data" : type == "Call" ? "tel:$data" : data;
              launchUrl(Uri.parse(urlString));
              Navigator.pop(context);
            },
            child: Text("Yes, $type"),
          ),
        ],
      ),
    );
  }

  Future<void> _saveToContacts(String number) async {
    if (await FlutterContacts.requestPermission()) {
      final newContact = Contact()..name.first = "Sniper Contact"..phones = [Phone(number)];
      await newContact.insert();
      if (!mounted) return; // Fixed: Async gap check
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Saved to Contacts!")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("AI SNIPER PRO"),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          PopupMenuButton<TextRecognitionScript>(
            icon: const Icon(Icons.language),
            onSelected: (s) {
              setState(() => currentScript = s);
              _updateTtsLanguage(s);
            },
            itemBuilder: (c) => [
              const PopupMenuItem(value: TextRecognitionScript.latin, child: Text("Latin / Tamil / English")),
              const PopupMenuItem(value: TextRecognitionScript.devanagiri, child: Text("Hindi / Devanagari")),
              const PopupMenuItem(value: TextRecognitionScript.chinese, child: Text("Chinese")),
              const PopupMenuItem(value: TextRecognitionScript.japanese, child: Text("Japanese")),
              const PopupMenuItem(value: TextRecognitionScript.korean, child: Text("Korean")),
            ],
          ),
          IconButton(
            icon: Icon(isSpeaking ? Icons.stop_circle : Icons.play_circle_fill),
            onPressed: () => isSpeaking ? flutterTts.stop() : flutterTts.speak(scannedText),
          ),
        ],
      ),
      drawer: Drawer(
        child: Column(
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Colors.black),
              child: Center(child: Text("HISTORY", style: TextStyle(color: Colors.white, fontSize: 20))),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: history.length,
                itemBuilder: (context, index) => ListTile(
                  title: Text(history[index], maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () {
                    setState(() => scannedText = history[index]);
                    Navigator.pop(context);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildMagicChips(),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 18, color: Colors.black),
                    children: _parseText(scannedText),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.black,
        onPressed: () async {
          if (_cameras.isEmpty) return;
          final result = await Navigator.push(context, MaterialPageRoute(builder: (c) => const CameraScreen()));
          if (result != null) {
            setState(() => scannedText = result);
            final prefs = await SharedPreferences.getInstance();
            history.insert(0, result);
            await prefs.setStringList('scan_history', history);
          }
        },
        label: const Text("SNIPE"),
        icon: const Icon(Icons.camera_alt),
      ),
    );
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with SingleTickerProviderStateMixin {
  CameraController? _controller;
  late AnimationController _scanController;
  bool isBusy = false;
  bool isFlash = false;
  double _zoom = 1.0;
  double _baseZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _scanController = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  }

  Future<void> _initCamera() async {
    _controller = CameraController(_cameras[0], ResolutionPreset.medium, enableAudio: false);
    await _controller!.initialize();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.dispose();
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) return const Scaffold(backgroundColor: Colors.black);
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onScaleStart: (d) => _baseZoom = _zoom,
        onScaleUpdate: (d) {
          _zoom = (_baseZoom * d.scale).clamp(1.0, 8.0);
          _controller!.setZoomLevel(_zoom);
          setState(() {});
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            CameraPreview(_controller!),
            AnimatedBuilder(
              animation: _scanController,
              builder: (context, child) => Positioned(
                top: MediaQuery.of(context).size.height * _scanController.value,
                left: 0, right: 0,
                child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                        color: Colors.redAccent,
                        // Fixed: Using .withValues instead of .withOpacity
                        boxShadow: [BoxShadow(color: Colors.redAccent.withValues(alpha: 0.5), blurRadius: 10, spreadRadius: 2)]
                    )
                ),
              ),
            ),
            Positioned(
              top: 50, left: 20, right: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 30), onPressed: () => Navigator.pop(context)),
                  IconButton(
                    icon: Icon(isFlash ? Icons.flash_on : Icons.flash_off, color: isFlash ? Colors.yellow : Colors.white, size: 30),
                    onPressed: () {
                      isFlash = !isFlash;
                      _controller!.setFlashMode(isFlash ? FlashMode.torch : FlashMode.off);
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
            Positioned(
              top: 100, left: 0, right: 0,
              child: Center(child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)), child: Text("${_zoom.toStringAsFixed(1)}x", style: const TextStyle(color: Colors.white)))),
            ),
            Positioned(
              bottom: 60, left: 0, right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: () async {
                    if (isBusy) return;
                    setState(() => isBusy = true);
                    HapticFeedback.mediumImpact();
                    final photo = await _controller!.takePicture();

                    if (!mounted) return; // Fixed: Async gap check

                    final cropped = await ImageCropper().cropImage(
                      sourcePath: photo.path,
                      maxWidth: 800,
                      uiSettings: [
                        AndroidUiSettings(
                          toolbarTitle: 'Focus Sniper',
                          toolbarColor: Colors.black,
                          toolbarWidgetColor: Colors.white,
                          lockAspectRatio: false,
                        ),
                      ],
                    );
                    if (cropped != null) {
                      final recognizer = TextRecognizer(script: currentScript);
                      final result = await recognizer.processImage(InputImage.fromFilePath(cropped.path));
                      await recognizer.close();
                      if (mounted) Navigator.pop(context, result.text);
                    }
                    setState(() => isBusy = false);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 85, width: 85,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        // Fixed: Using .withValues
                        border: Border.all(color: isBusy ? Colors.redAccent : Colors.white, width: 4)
                    ),
                    child: Center(child: isBusy ? const CircularProgressIndicator(color: Colors.redAccent) : const Icon(Icons.camera_alt, color: Colors.white, size: 35)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}