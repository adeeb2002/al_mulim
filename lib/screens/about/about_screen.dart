import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../../services/screen_service.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String title = 'مبتغى هذا التطبيق / للتواصل';
  static const String whatsapp = '+972593282184';

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(const ClipboardData(text: whatsapp));
    messenger.showSnackBar(const SnackBar(content: Text('نُسخ الرقم.')));
  }

  Future<void> _openChat(BuildContext context) async {
    final opened = await ScreenService.openUrl(
      'https://wa.me/${whatsapp.substring(1)}',
    );
    if (!opened && context.mounted) await _copy(context);
  }

  static const List<String> _paragraphs = [
    'لم يُبنَ هذا التطبيق ليكون مجرد أداة تُكدِّس الملفات أو تُحصي الأرقام، بل ليكون رفيقاً هادئاً يجمع شتات طالب العلم في مكان واحد؛ فلا يضيع وقته بين البرامج، ولا يتشتت ذهنه عن أصل المقصد.',
    'أردناه عوناً على حفظ المتون وضبط المراجعة بالتكرار المنظّم، والقراءة المتأنية للكتب والمصنفات، ومتابعة الورد القرآني، وإدارة المهام اليومية، مع رعاية الجانب الباطني عبر الرياضات القلبية؛ ليجتمع في يوم الطالب علمٌ يُضبط، وعملٌ يُتابَع، وقلبٌ يُعمَّر.',
    'فإن انتفعت منه بحرفٍ أو استقامت به خطوةٌ في طلب العلم، فاجعل نصيبك منه دعوةً صالحةً بظهر الغيب، وابقَ على أصل النية: إخلاصاً لله، وطلباً للعلم النافع.',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.pureWhite,
      appBar: AppBar(title: const Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
        children: [
          const Text(
            'مبتغى «${AppConstants.appName}»',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppConstants.fontFamily,
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: AppConstants.primaryDark,
              height: 1.8,
            ),
          ),
          const SizedBox(height: 18),
          for (final p in _paragraphs)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                p,
                textAlign: TextAlign.justify,
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 17,
                  height: 2.1,
                ),
              ),
            ),
          const Divider(height: 28),
          const Text(
            'للتواصل عبر واتساب',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppConstants.fontFamily,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            whatsapp,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: () => _openChat(context),
                icon: const Icon(Icons.chat_rounded),
                label: const Text('فتح المحادثة'),
              ),
              OutlinedButton.icon(
                onPressed: () => _copy(context),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('نسخ الرقم'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
