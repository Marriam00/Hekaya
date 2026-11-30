import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../data/models.dart';
import '../../data/repositories/repository_scope.dart';
import '../auth/auth_repository_scope.dart';
import '../auth/widgets/settings_sign_out_button.dart';
import '../shared/widgets/app_filter_chip.dart';
import '../shared/widgets/app_header.dart';
import '../shared/widgets/member_avatar.dart';
import '../shared/widgets/section_heading.dart';

class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({
    super.key,
    required this.onOpenLibrary,
    required this.onOpenBorrowing,
  });

  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenBorrowing;

  @override
  Widget build(BuildContext context) {
    final repositories = RepositoryScope.of(context);
    return ListenableBuilder(
      listenable: repositories.changes,
      builder: (context, _) {
        final profile = repositories.profiles.currentProfile;
        return Column(
          children: [
            const AppHeader(
              showBrand: false,
              sectionLabel: 'Profile & Settings',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageMargin,
                  AppSpacing.spaceLg,
                  AppSpacing.pageMargin,
                  AppSpacing.spaceXl,
                ),
                children: [
                  Center(
                    child: MemberAvatar(
                      name: profile.displayName,
                      size: AppSpacing.settingsAvatarSize,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.spaceSm),
                  Text(
                    profile.displayName,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (profile.bio.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.spaceXs),
                    Text(
                      profile.bio,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.spaceSm),
                  Text(
                    profile.email.isNotEmpty
                        ? profile.email
                        : AuthRepositoryScope.maybeOf(context)
                                  ?.currentUser
                                  ?.email ??
                              '',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.spaceXs),
                  Text(
                    'Member since ${_monthYear(profile.createdAt)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.spaceSm),
                  Center(
                    child: OutlinedButton(
                      onPressed: () => _editProfile(context, profile),
                      child: const Text('Edit Profile'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.spaceLg),
                  SectionHeading(title: 'Your Account'),
                  const SizedBox(height: AppSpacing.spaceSm),
                  Card(
                    color: AppColors.surfaceContainer,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.menu_book_outlined),
                          title: const Text('My Library'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: onOpenLibrary,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.swap_horiz_rounded),
                          title: const Text('Borrowing & Lending'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: onOpenBorrowing,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.spaceLg),
                  SectionHeading(title: 'Book Preferences'),
                  const SizedBox(height: AppSpacing.spaceSm),
                  Card(
                    color: AppColors.surfaceContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.gutter),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Default visibility for new books',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.spaceSm),
                          Wrap(
                            spacing: AppSpacing.spaceSm,
                            children: [
                              AppFilterChip(
                                label: 'Public',
                                selected:
                                    profile.defaultBookVisibility ==
                                    BookVisibility.public,
                                paddedTapTarget: true,
                                onSelected: (_) => _saveVisibility(
                                  context,
                                  profile,
                                  BookVisibility.public,
                                ),
                              ),
                              AppFilterChip(
                                label: 'Private',
                                selected:
                                    profile.defaultBookVisibility ==
                                    BookVisibility.private,
                                paddedTapTarget: true,
                                onSelected: (_) => _saveVisibility(
                                  context,
                                  profile,
                                  BookVisibility.private,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: AppSpacing.spaceLg),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Allow borrowing'),
                            value: profile.allowBorrowing,
                            onChanged: (value) async {
                              try {
                                await repositories.profiles.updatePreferences(
                                  allowBorrowing: value,
                                );
                                await repositories.books.setPublicBookLending(
                                  profile.id,
                                  value,
                                );
                              } catch (_) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not update borrowing. Please try again.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.spaceXl),
                  const SettingsSignOutButton(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _editProfile(BuildContext context, Profile profile) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditProfileDialog(profile: profile),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated.')));
    }
  }

  Future<void> _saveVisibility(
    BuildContext context,
    Profile profile,
    BookVisibility visibility,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final repositories = RepositoryScope.of(context);
    try {
      await repositories.profiles.updatePreferences(
        defaultBookVisibility: visibility,
      );
      await repositories.books.setDefaultVisibility(visibility);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not update visibility. Please try again.'),
        ),
      );
    }
  }

  String _monthYear(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.profile});

  final Profile profile;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.displayName);
    _bioController = TextEditingController(text: widget.profile.bio);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MemberAvatar(
              name: widget.profile.displayName,
              size: AppSpacing.profileAvatarSize,
            ),
            const SizedBox(height: AppSpacing.gutterCompact),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: AppSpacing.gutterCompact),
            TextField(
              controller: _bioController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Bio'),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.spaceSm),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter a display name.');
      return;
    }
    if (name.length > 60) {
      setState(() => _error = 'Display name must be 60 characters or fewer.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await RepositoryScope.of(context).profiles.saveProfile(
        widget.profile.copyWith(
          displayName: name,
          bio: _bioController.text.trim(),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not update your profile. Please try again.';
        });
      }
    }
  }
}
