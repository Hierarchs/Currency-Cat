import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'motion.dart';

const minPeople = 2, maxPeople = 30;

String defaultPersonName(int i) => i == 0 ? 'You' : 'Person ${i + 1}';

/// How many people split a bill, with buttons for more or fewer.
class PeopleCard extends StatelessWidget {
  const PeopleCard({super.key, required this.count, required this.onChanged});
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
    child: Row(
      children: [
        const Expanded(child: Text('People', style: cardTitleStyle)),
        RoundButton(
          tooltip: 'Remove a person',
          onPressed: count > minPeople ? () => onChanged(count - 1) : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(
          width: 52,
          child: Center(
            child: RollingText(
              '$count',
              semanticsLabel: '$count people',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 24),
            ),
          ),
        ),
        RoundButton(
          tooltip: 'Add a person',
          onPressed: count < maxPeople ? () => onChanged(count + 1) : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
  );
}
