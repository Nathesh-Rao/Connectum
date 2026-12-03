import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/debug/seed_ui.dart';
import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/tour/tour.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/features/chats/chats.dart';
import 'package:connectum/features/settings/settings.dart';
import 'profile_controller.dart';
import 'profile_texts.dart';
import 'widgets/logout_sheet.dart';
import 'widgets/profile_identity_card.dart';
import 'widgets/profile_photo_sheet.dart';
import 'widgets/profile_row.dart';

class ProfileView extends GetView<ProfileController> {
  const ProfileView({super.key});

  Future<void> _openSwitcher(BuildContext context) {
    controller.prepareSwitcher();
    return AppBottomSheet.show<void>(
      context,
      title: 'Enterprises',
      child: EnterpriseSwitcherSheet(controller: controller.switcher),
    );
  }

  Future<void> _openPhotoSheet(BuildContext context) =>
      AppBottomSheet.show<void>(
        context,
        title: 'Profile photo',
        child: ProfilePhotoSheet(
          hasPhoto: controller.hasPhoto,
          onPick: controller.changePhoto,
          onRemove: controller.removePhoto,
        ),
      );

  Future<void> _confirmLogOut(BuildContext context) async {
    final unsent = await controller.unsentCount();
    if (!context.mounted) return;
    await _showLogOut(context, unsent);
  }

  Future<void> _showLogOut(BuildContext context, int unsent) =>
      AppBottomSheet.show<void>(
        context,
        title: 'Log out of Connectum?',
        child: LogoutSheet(controller: controller, unsent: unsent),
      );

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return AppScaffold(
      isScrollable: false,
      padding: EdgeInsets.zero,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                AppButton.icon(
                  icon: Icons.arrow_back,
                  semanticLabel: 'Back',
                  onPressed: Get.back,
                ),
                const Text('Profile', style: AppText.heading),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              child: Obx(() {
                // Read here so the view rebuilds on a sign-in change, a
                // connection change or a seed variant switch.
                SeedUi.profileVariant.value;
                c.store.identity.value;
                c.connectivity.state.value;
                c.record.value;
                final email = c.email;
                final category = c.category;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KeyedSubtree(
                      key: c.profileTour?.identityKey,
                      child: ProfileIdentityCard(
                        name: c.name,
                        username: c.username,
                        organisation: c.organisation,
                        presence: c.presence,
                        status: c.status,
                        designation: c.designation,
                        roles: c.roles,
                        statusKey: c.profileTour?.statusKey,
                        onStatusTap: c.openStatus,
                        picture: c.picture,
                        progress: c.isPhotoBusy.value
                            ? (c.photoProgress.value ?? 0)
                            : null,
                        isPreparingPhoto: c.isPreparingPhoto.value,
                        onPhotoTap: c.isPhotoBusy.value
                            ? null
                            : () => _openPhotoSheet(context),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    ProfileGroup(
                      title: 'ACCOUNT',
                      children: [
                        if (c.connectumId.isNotEmpty)
                          ProfileInfoRow(
                            label: 'Connectum ID',
                            value: c.connectumId,
                            valueStyle: AppText.body.copyWith(
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.5,
                            ),
                            onTap: c.copyConnectumId,
                            trailing: _CopyIcon(isCopied: c.isCopied),
                          ),
                        if (email.isNotEmpty)
                          ProfileInfoRow(label: 'Email', value: email),
                        if (category.isNotEmpty)
                          ProfileInfoRow(label: 'Category', value: category),
                        ProfileActionRow(
                          icon: Icons.badge_outlined,
                          title: ProfileTexts.detailsTitle,
                          subtitle:
                              'Gender, birthday, address, education, skills',
                          onTap: c.openDetails,
                        ),
                        ProfileActionRow(
                          icon: Icons.qr_code_2_rounded,
                          title: 'My QR code',
                          subtitle: 'Let people connect with you',
                          onTap: () => c.openQr(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    ProfileGroup(
                      title: 'WORKSPACE',
                      children: [
                        KeyedSubtree(
                          key: c.profileTour?.switchKey,
                          child: ProfileActionRow(
                            icon: Icons.swap_horiz_rounded,
                            title: 'Switch enterprise',
                            subtitle: c.organisation,
                            onTap: () => _openSwitcher(context),
                          ),
                        ),
                        ProfileActionRow(
                          icon: Icons.lock_outline,
                          title: 'Password',
                          subtitle: c.hasPassword
                              ? 'Change or remove your password'
                              : 'Sign in without waiting for a code',
                          onTap: () => c.openPassword(context),
                        ),
                        KeyedSubtree(
                          key: c.profileTour?.securityKey,
                          child: ProfileActionRow(
                            icon: Icons.shield_outlined,
                            title: 'Security',
                            subtitle: 'Devices and encryption',
                            onTap: c.openSecurity,
                          ),
                        ),
                        ProfileActionRow(
                          icon: Icons.play_circle_outline,
                          title: 'Experience the introduction',
                          subtitle: 'Replay the welcome tour',
                          onTap: c.replayIntroduction,
                        ),
                      ],
                    ),
                    if (c.tour != null) ...[
                      const SizedBox(height: AppSpacing.xl),
                      ProfileGroup(
                        title: TourTexts.sectionTitle,
                        children: [
                          KeyedSubtree(
                            key: c.profileTour?.replayKey,
                            child: ProfileActionRow(
                              icon: Icons.explore_outlined,
                              title: TourTexts.replayTitle,
                              subtitle: TourTexts.replaySubtitle,
                              onTap: c.replayTours,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (c.logs != null) ...[
                      const SizedBox(height: AppSpacing.xl),
                      LogsSettingsTile(controller: c.logs!),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    AppButton.secondary(
                      label: 'Log out',
                      leadingIcon: Icons.logout,
                      isDanger: true,
                      onPressed: () => _confirmLogOut(context),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Obx(() {
                      final version = c.version.value;
                      if (version == null) return const SizedBox.shrink();
                      return Text(
                        'Connectum $version',
                        textAlign: TextAlign.center,
                        style: AppText.caption.copyWith(color: AppColors.muted),
                      );
                    }),
                    if (SeedUi.isActive) _SeedChips(show: _showLogOut),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyIcon extends StatelessWidget {
  const _CopyIcon({required this.isCopied});

  final RxBool isCopied;

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => AnimatedSwitcher(
        duration: AppDurations.base,
        child: isCopied.value
            ? const Row(
                key: ValueKey('copied'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Copied', style: AppText.copiedLabel),
                  SizedBox(width: AppSpacing.xs),
                  Icon(Icons.check, size: 18, color: AppColors.yesDot),
                ],
              )
            : const Icon(
                Icons.copy_rounded,
                key: ValueKey('copy'),
                size: 18,
                color: AppColors.muted,
              ),
      ),
    );
  }
}

/// Debug only (SEED_UI=1): switches the Profile fixtures and opens the log
/// out sheet without signing anyone out.
class _SeedChips extends StatelessWidget {
  const _SeedChips({required this.show});

  final Future<void> Function(BuildContext context, int unsent) show;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.xs,
        children: [
          for (final v in ['typical', 'long', 'sparse'])
            ActionChip(
              label: Text(v),
              onPressed: () => SeedUi.profileVariant.value = v,
            ),
          ActionChip(
            label: const Text('sheet'),
            onPressed: () => show(context, 0),
          ),
          ActionChip(
            label: const Text('sheet · 3 unsent'),
            onPressed: () => show(context, 3),
          ),
        ],
      ),
    );
  }
}
