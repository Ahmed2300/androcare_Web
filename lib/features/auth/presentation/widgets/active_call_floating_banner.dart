import 'dart:async';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:flutter/material.dart';

class ActiveCallFloatingBanner extends StatefulWidget {
  const ActiveCallFloatingBanner({super.key});

  @override
  State<ActiveCallFloatingBanner> createState() =>
      _ActiveCallFloatingBannerState();
}

class _ActiveCallFloatingBannerState extends State<ActiveCallFloatingBanner>
    with SingleTickerProviderStateMixin {
  StreamSubscription<VoIPCallEvent>? _callEventSubscription;
  bool _isVisible = false;
  String _callerName = '';

  late final AnimationController _animationController;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.5),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeOutBack,
      ),
    );

    final voipService = getIt<VoIPCallService>();

    // Initial check in case it's already ringing when mounted
    if (voipService.isIncomingCallRinging &&
        voipService.pendingCallData != null) {
      _callerName = voipService.pendingCallData!.callerName;
      _showBanner();
    }

    // Listen to call events to show or hide the banner
    _callEventSubscription = voipService.callEventStream.listen((event) {
      if (!mounted) return;

      if (event.type == VoIPCallEventType.incoming) {
        setState(() {
          _callerName = event.callerName ?? '';
        });
        _showBanner();
      } else {
        _hideBanner();
      }
    });
  }

  void _showBanner() {
    if (!_isVisible) {
      setState(() => _isVisible = true);
      unawaited(_animationController.forward());
    }
  }

  void _hideBanner() {
    if (_isVisible) {
      unawaited(
        _animationController.reverse().then((_) {
          if (mounted) {
            setState(() => _isVisible = false);
          }
        }),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_callEventSubscription?.cancel());
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isVisible) return const SizedBox.shrink();

    return Positioned(
      top: MediaQuery.of(context).padding.top + 16,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _slideAnimation,
        child: Material(
          elevation: 12,
          borderRadius: BorderRadius.circular(16),
          color: Colors.white,
          shadowColor: Colors.black45,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.video_call,
                        color: AppColors.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'مكالمة واردة',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textSecondaryLight,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _callerName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimaryLight,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          unawaited(
                            getIt<VoIPCallService>().rejectActiveCallProgrammatically(),
                          );
                        },
                        icon: const Icon(Icons.call_end, color: Colors.white),
                        label: const Text('رفض', style: TextStyle(color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          unawaited(
                            getIt<VoIPCallService>().acceptActiveCallProgrammatically(),
                          );
                        },
                        icon: const Icon(Icons.call, color: Colors.white),
                        label: const Text('رد', style: TextStyle(color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
