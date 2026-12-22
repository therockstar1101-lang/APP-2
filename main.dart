import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;
final dark = ValueNotifier<bool>(false);
const logo = 'assets/bhasha_buddy_logo.png';
const pink = Color(0xFFD9408F);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  dark.value = prefs.getBool('dark') ?? false;
  runApp(ValueListenableBuilder<bool>(
    valueListenable: dark,
    builder: (_, d, __) => MaterialApp(
      title: 'Bhasha Buddy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: pink),
      darkTheme: ThemeData(colorSchemeSeed: pink, brightness: Brightness.dark),
      themeMode: d ? ThemeMode.dark : ThemeMode.light,
      home: prefs.getString('name') == null ? const ProfileScreen(setup: true) : const HomeScreen(),
    ),
  ));
}

Widget page(String title, List<Widget> children, {List<Widget>? actions}) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: children)));
void open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
void copy(BuildContext c, String s) {
  Clipboard.setData(ClipboardData(text: s));
  toast(c, 'Copied');
}

class ProfileScreen extends StatefulWidget {
  final bool setup;
  const ProfileScreen({super.key, this.setup = false});
  @override
  State<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends State<ProfileScreen> {
  final name = TextEditingController(text: prefs.getString('name'));
  final age = TextEditingController(text: prefs.getInt('age')?.toString());
  String? found = prefs.getString('found');
  String? photo = prefs.getString('photo');

  Future<void> pick() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 400, imageQuality: 80);
      if (f == null) return;
      final data = base64Encode(await f.readAsBytes());
      await prefs.setString('photo', data);
      if (mounted) setState(() => photo = data);
    } catch (_) {
      if (mounted) toast(context, 'Could not open that image');
    }
  }

  Future<void> save() async {
    final a = int.tryParse(age.text);
    if (name.text.trim().isEmpty || a == null || a < 5 || a > 80 || found == null) {
      toast(context, 'Enter your name, an age from 5 to 80 and where you found us');
      return;
    }
    await prefs.setString('name', name.text.trim());
    await prefs.setInt('age', a);
    await prefs.setString('found', found!);
    if (!mounted) return;
    if (widget.setup) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } else {
      toast(context, 'Saved');
    }
  }

  @override
  Widget build(BuildContext context) => page(widget.setup ? 'Welcome to Bhasha Buddy' : 'Profile', [
        if (widget.setup)
          Image.asset(logo, height: 140)
        else ...[
          Center(
              child: CircleAvatar(
                  radius: 55,
                  backgroundImage: photo == null ? null : MemoryImage(base64Decode(photo!)),
                  child: photo == null ? const Icon(Icons.person, size: 55) : null)),
          TextButton(onPressed: pick, child: const Text('Add or change photo')),
        ],
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Age (5 to 80)')),
        const SizedBox(height: 16),
        const Text('Where did you find Bhasha Buddy?'),
        Wrap(spacing: 8, children: [
          for (final o in ['Social Media', 'Friends', 'Teachers', 'Other'])
            ChoiceChip(label: Text(o), selected: found == o, onSelected: (_) => setState(() => found = o)),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: save, child: Text(widget.setup ? 'Continue' : 'Save')),
      ]);
}

List<dynamic> history() => jsonDecode(prefs.getString('history') ?? '[]');
Future<void> store(List<dynamic> h) => prefs.setString('history', jsonEncode(h));

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  final input = TextEditingController();
  String output = '';
  bool hindiFirst = true, busy = false;

  Future<void> translate() async {
    final text = input.text.trim();
    if (text.isEmpty) return toast(context, 'Type something to translate');
    if (prefs.getBool('auto') ?? true) hindiFirst = RegExp(r'[\u0900-\u097F]').hasMatch(text);
    final from = hindiFirst ? TranslateLanguage.hindi : TranslateLanguage.english;
    final to = hindiFirst ? TranslateLanguage.english : TranslateLanguage.hindi;
    setState(() {
      busy = true;
      output = '';
    });
    final translator = OnDeviceTranslator(sourceLanguage: from, targetLanguage: to);
    try {
      final models = OnDeviceTranslatorModelManager();
      for (final l in [from, to]) {
        if (!await models.isModelDownloaded(l.bcpCode)) {
          await models.downloadModel(l.bcpCode, isWifiRequired: false).timeout(const Duration(minutes: 2));
        }
      }
      output = await translator.translateText(text);
      await store([
        {'in': text, 'out': output, 'dir': hindiFirst ? 'Hindi → English' : 'English → Hindi'},
        ...history().take(99)
      ]);
    } catch (_) {
      if (mounted) toast(context, 'Translation failed. Check your internet and try again.');
    } finally {
      translator.close();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => page('Bhasha Buddy', [
        Row(children: [
          Image.asset(logo, height: 64),
          const SizedBox(width: 12),
          Expanded(child: Text('Namaste, ${prefs.getString('name')}', style: Theme.of(context).textTheme.titleLarge)),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 8, children: [
          for (final h in [true, false])
            ChoiceChip(
                label: Text(h ? 'Hindi → English' : 'English → Hindi'),
                selected: hindiFirst == h,
                onSelected: (_) => setState(() {
                      hindiFirst = h;
                      prefs.setBool('auto', false);
                    })),
        ]),
        TextField(controller: input, minLines: 3, maxLines: 8, decoration: const InputDecoration(labelText: 'Enter text')),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy ? null : translate, child: const Text('Translate')),
        TextButton(
            onPressed: () => setState(() {
                  input.clear();
                  output = '';
                }),
            child: const Text('Clear')),
        if (busy) const LinearProgressIndicator(),
        if (output.isNotEmpty)
          Card(
              child: Column(children: [
            Padding(padding: const EdgeInsets.all(16), child: SelectableText(output)),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(tooltip: 'Copy', onPressed: () => copy(context, output), icon: const Icon(Icons.copy)),
              IconButton(tooltip: 'Share', onPressed: () => Share.share(output), icon: const Icon(Icons.share)),
            ]),
          ])),
        const Text('Powered by Google Translate'),
      ], actions: [
        for (final (icon, screen) in const [
          (Icons.history, HistoryScreen()),
          (Icons.person, ProfileScreen()),
          (Icons.settings, SettingsScreen()),
        ])
          IconButton(
              icon: Icon(icon),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
                if (mounted) setState(() {});
              }),
      ]);
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryState();
}

class _HistoryState extends State<HistoryScreen> {
  @override
  Widget build(BuildContext context) {
    final h = history();
    return page('History', [
      if (h.isEmpty) const Text('No translations yet.'),
      for (var i = 0; i < h.length; i++)
        Card(
            child: ExpansionTile(title: Text(h[i]['in'], maxLines: 1), subtitle: Text(h[i]['dir']), children: [
          Padding(padding: const EdgeInsets.all(16), child: SelectableText('${h[i]['in']}\n\n${h[i]['out']}')),
          TextButton(onPressed: () => copy(context, h[i]['out']), child: const Text('Copy')),
          TextButton(
              onPressed: () async {
                await store(h..removeAt(i));
                setState(() {});
              },
              child: const Text('Delete')),
        ])),
    ]);
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> clear(BuildContext context) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(title: const Text('Clear all history?'), actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
            ]));
    if (yes == true) await store([]);
  }

  @override
  Widget build(BuildContext context) => page('Settings', [
        ValueListenableBuilder<bool>(
            valueListenable: dark,
            builder: (_, d, __) => SwitchListTile(
                title: const Text('Dark mode'),
                value: d,
                onChanged: (v) {
                  dark.value = v;
                  prefs.setBool('dark', v);
                })),
        StatefulBuilder(
            builder: (_, set) => SwitchListTile(
                title: const Text('Detect language automatically'),
                value: prefs.getBool('auto') ?? true,
                onChanged: (v) => set(() {
                      prefs.setBool('auto', v);
                    }))),
        ListTile(title: const Text('Clear translation history'), onTap: () => clear(context)),
        ListTile(
            title: const Text('Who Built This Application?'),
            onTap: () => open(
                context,
                page('Who Built This Application?', [
                  Image.asset(logo, height: 160),
                  const Text('Developed by:\nKaushal & Namrata', textAlign: TextAlign.center, style: TextStyle(fontSize: 22)),
                ]))),
        ListTile(
            title: const Text('Privacy Policy'),
            onTap: () => open(
                context,
                page('Privacy Policy', const [
                  Text('Your name, age, photo and history are stored in this app on your device. '
                      'Translation runs on the device using Google ML Kit. ML Kit downloads language files '
                      'and may send Google usage and diagnostic data.'),
                ]))),
        ListTile(title: const Text('About App'), subtitle: const Text('Bhasha Buddy, version 1.0.0'), leading: Image.asset(logo, width: 40)),
      ]);
}
