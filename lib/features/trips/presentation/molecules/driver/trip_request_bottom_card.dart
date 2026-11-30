import 'dart:async';

import 'package:auronix_app/app/design/theme/app_colors.dart';
import 'package:auronix_app/app/design/theme/theme_extensions.dart';
import 'package:auronix_app/features/trips/domain/models/request/trip_request.dart';
import 'package:auronix_app/features/trips/presentation/molecules/driver/trip_request_info.dart';
import 'package:auronix_app/shared/atoms/buttons/app_button.dart';
import 'package:auronix_app/shared/atoms/text/app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class TripRequestBottomCard extends StatefulWidget {
  const TripRequestBottomCard({
    required this.request,
    required this.onAccept,
    required this.onReject,
    this.isLoading = false,
    this.timeout = const Duration(seconds: 15),
    super.key,
  });

  final TripRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final bool isLoading;
  final Duration timeout;

  @override
  State<TripRequestBottomCard> createState() => _TripRequestBottomCardState();
}

class _TripRequestBottomCardState extends State<TripRequestBottomCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _countdown;
  Timer? _timer;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _countdown = AnimationController(vsync: this);
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    _resolved = false;
    final timeout = widget.timeout.isNegative ? Duration.zero : widget.timeout;
    _countdown.duration = timeout;
    _countdown.reverse(from: 1);
    _timer = Timer(timeout, () {
      _countdown.value = 0;
      _resolve(widget.onReject);
    });
  }

  void _resolve(VoidCallback callback) {
    if (_resolved) return;
    _timer?.cancel();
    _countdown.stop();
    setState(() => _resolved = true);
    callback();
  }

  @override
  void didUpdateWidget(covariant TripRequestBottomCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.id != widget.request.id) {
      _startCountdown();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _countdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final isLoading = widget.isLoading;
    final cardBg = context.appColors.mapCardBg;
    final textColor = context.appColors.text;
    final mutedColor = context.appColors.textSecondary;

    return Container(
      margin: EdgeInsets.all(12.r),
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header ────────────────────────────────────────────────────
          Row(
            children: [
              Flexible(
                child: AppText(
                  request.clientName,
                  variant: AppTextVariant.titleSmall,
                  color: textColor,
                  fontWeight: FontWeight.w700,
                  maxLines: 1,
                ),
              ),
              8.horizontalSpace,
              Icon(Icons.star_rounded, color: AppColors.third, size: 16.r),
              4.horizontalSpace,
              AppText(
                request.clientRating.toStringAsFixed(1),
                variant: AppTextVariant.bodySmall,
                color: textColor,
              ),
              const Spacer(),
              AppText(
                '${request.distanceKm} km',
                variant: AppTextVariant.bodySmall,
                color: mutedColor,
              ),
              12.horizontalSpace,
              SizedBox(
                width: 24,
                height: 24,
                child: AnimatedBuilder(
                  animation: _countdown,
                  builder: (context, child) => CircularProgressIndicator(
                    value: _countdown.value,
                    strokeWidth: 3,
                    semanticsLabel: 'Tiempo restante de la oferta',
                  ),
                ),
              ),
            ],
          ),
          12.verticalSpace,

          // ── Origen / Destino ──────────────────────────────────────────
          TripRequestInfoRow(
            label: 'Origen:',
            address: request.originAddress,
            eta: request.originEta,
          ),
          6.verticalSpace,
          TripRequestInfoRow(
            label: 'Destino:',
            address: request.destinationAddress,
            eta: request.destinationEta,
          ),
          8.verticalSpace,

          // ── Tarifa ───────────────────────────────────────────────────
          Row(
            children: [
              AppText(
                'Tarifa Est.: ',
                variant: AppTextVariant.bodySmall,
                color: mutedColor,
              ),
              AppText(
                '\$${request.estimatedFare.toStringAsFixed(2)}',
                variant: AppTextVariant.bodyMedium,
                color: AppColors.third,
                fontWeight: FontWeight.w700,
              ),
            ],
          ),
          16.verticalSpace,

          // ── Botones ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'RECHAZAR',
                  variant: AppButtonVariant.outlined,
                  isDisabled: isLoading || _resolved,
                  onPressed: () => _resolve(widget.onReject),
                  expand: true,
                ),
              ),
              12.horizontalSpace,
              Expanded(
                child: AppButton(
                  label: 'ACEPTAR',
                  variant: AppButtonVariant.filled,
                  isLoading: isLoading,
                  isDisabled: _resolved,
                  onPressed: () => _resolve(widget.onAccept),
                  expand: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
