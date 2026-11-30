import 'package:flutter/material.dart';

class DriverAvailabilitySwitch extends StatelessWidget {
  const DriverAvailabilitySwitch({
    required this.isAvailable,
    required this.cooperativeName,
    required this.onChanged,
    super.key,
  });

  final bool isAvailable;
  final String cooperativeName;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = isAvailable ? Colors.green : Colors.grey;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Icon(
            isAvailable ? Icons.check_circle : Icons.pause_circle,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAvailable ? 'Disponible' : 'No disponible',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
                Text(
                  cooperativeName,
                  key: const Key('driver_cooperative_name'),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('driver_availability_switch'),
            value: isAvailable,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
