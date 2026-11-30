import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/home/presentation/bloc/driver-bloc/home_driver_bloc.dart';
import 'package:auronix_app/features/home/presentation/molecules/client/client_home_hero_content.dart';
import 'package:auronix_app/features/home/presentation/molecules/driver/driver_availability_switch.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/driver_cooperative_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class DriverHomeHero extends StatefulWidget {
  const DriverHomeHero({super.key});

  @override
  State<DriverHomeHero> createState() => _DriverHomeHeroState();
}

class _DriverHomeHeroState extends State<DriverHomeHero> {
  @override
  void initState() {
    super.initState();
    context.read<HomeDriverBloc>().add(GetCurrentLocationEvent());
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeDriverBloc, HomeDriverState>(
      builder: (context, state) {
        final firstName = state.dataProfile.firstName.isNotEmpty
            ? FormsHelpers.getTextTransform(
                state.dataProfile.firstName,
                capitalize: true,
              )
            : 'Usuario';

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClientHomeHeroContent(
              firstName: firstName,
              address: state.currentAddress,
              isLoadingAddress: state.isLoadingAddress,
              onRefreshLocation: () =>
                  context.read<HomeDriverBloc>().add(GetCurrentLocationEvent()),
            ),
            DriverAvailabilitySwitch(
              isAvailable: state.isAvailable,
              cooperativeName: DriverCooperativeInfo.placeholder().nombre,
              onChanged: (_) => context.read<HomeDriverBloc>().add(
                const HomeDriverToggleAvailabilityEvent(),
              ),
            ),
          ],
        );
      },
    );
  }
}
