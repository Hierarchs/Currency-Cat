import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/home_widget.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import '../widgets/tool.dart';
import 'shell.dart';

/// The same as in pubspec.yaml. A test checks that.
const appVersion = '1.14.0';

final _day = DateFormat('d\u00A0MMM\u00A0y'); // Keeps the date on one line.

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final last = app.lastBackup, pins = app.pinned;
    return PageBody(
      title: 'Settings',
      tool: Tool.settings,
      children: [
        const _Title('Appearance', first: true),
        ChoiceRow(
          options: const [
            (ThemeMode.system, 'Same as phone'),
            (ThemeMode.light, 'Light'),
            (ThemeMode.dark, 'Dark'),
          ],
          selected: app.theme,
          onChanged: (mode) => app.theme = mode,
        ),
        const _Title('Currencies'),
        RowsCard([
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 2, 8, 2),
            child: RatesStatus(),
          ),
          _Row(
            icon: Icons.push_pin_outlined,
            title: 'Pinned currencies',
            note: pins.isEmpty ? 'None yet' : pins.join(', '),
            onTap: () => editPins(context),
          ),
        ]),
        if (hasHomeWidget) ...[
          const _Title('Home screen widget'),
          RowsCard([
            if (app.addWidget case final add?)
              _Row(
                icon: Icons.widgets_outlined,
                title: 'Add the widget',
                note: 'Convert without opening the app',
                onTap: add,
              ),
            const _Row(
              icon: Icons.touch_app_outlined,
              title: 'Change what it does',
              note:
                  'On the widget, tap the name at the top to pick another '
                  'converter, and tap a unit to change it. Your pinned '
                  'currencies come first.',
            ),
          ]),
        ],
        const _Title('Your things'),
        RowsCard([
          _Row(
            icon: Icons.settings_backup_restore_rounded,
            title: 'Backup and restore',
            note: last == null ? 'Not saved yet' : 'Saved ${_day.format(last)}',
            onTap: () => ShellScope.of(context).openTool(Tool.backup),
          ),
        ]),
        const _Title('About'),
        RowsCard([
          const _Row(
            icon: Icons.info_outline_rounded,
            title: 'Conversion Cat',
            note: 'Version $appVersion',
          ),
          _Row(
            icon: Icons.description_outlined,
            title: 'Licenses',
            note: 'The free software and fonts this app uses',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Conversion Cat',
              applicationVersion: appVersion,
            ),
          ),
        ]),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.first = false});
  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, first ? -14 : 0),
    child: SectionTitle(text),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.note,
    this.onTap,
  });
  final IconData icon;
  final String title, note;

  /// Null when there's nothing to open.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.35,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ],
      ),
    ),
  );
}
