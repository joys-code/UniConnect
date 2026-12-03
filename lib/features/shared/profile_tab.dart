import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/loading_state.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/app_user.dart';
import '../../providers/auth_provider.dart';
import '../auth/auth_form_header.dart';
import '../auth/auth_guard.dart';

const int _maxPhotoBytes = 1024 * 1024; // 1 MB limit for base64 upload

/// Settings-style Profile tab displaying photo, name, email, department, and
/// role, with actions for editing name/photo, changing password, and logout.
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, this.user});

  final AppUser? user;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab>
    with AutomaticKeepAliveClientMixin {
  String? _refreshError;
  bool _busyPhoto = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _refresh() async {
    try {
      await context.read<AuthProvider>().refreshProfile();
      if (mounted && _refreshError != null) {
        setState(() => _refreshError = null);
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _refreshError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _refreshError = 'Could not refresh profile.');
      }
    }
  }

  Future<void> _editName(AppUser user) async {
    final auth = context.read<AuthProvider>();
    final nextName = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initialName: user.name),
    );

    if (nextName != null && nextName != user.name && mounted) {
      await runWithFeedback(
        context,
        () => auth.updateProfile(name: nextName),
        success: 'Name updated',
      );
    }
  }

  Future<void> _editPhoto(AppUser user) async {
    final choice = await showModalBottomSheet<_PhotoAction>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        final t = AppTypography.of(ctx);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Profile photo', style: t.sectionTitle),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.photo_library_outlined),
                      title: const Text('Choose image file'),
                      subtitle: const Text('PNG or JPG up to 1 MB'),
                      onTap: () => Navigator.pop(ctx, _PhotoAction.pickFile),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('photo-action-url'),
                      leading: const Icon(Icons.link_rounded),
                      title: const Text('Use image URL'),
                      subtitle: const Text('Paste a direct HTTPS image link'),
                      onTap: () => Navigator.pop(ctx, _PhotoAction.enterUrl),
                    ),
                    if (user.photoUrl.isNotEmpty) ...[
                      const Divider(height: 1),
                      ListTile(
                        key: const Key('photo-action-remove'),
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          color: c.error,
                        ),
                        title: Text(
                          'Remove current photo',
                          style: t.bodyMedium.copyWith(color: c.error),
                        ),
                        onTap: () => Navigator.pop(ctx, _PhotoAction.remove),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || choice == null) return;
    switch (choice) {
      case _PhotoAction.pickFile:
        await _pickPhotoFile();
      case _PhotoAction.enterUrl:
        await _enterPhotoUrl(user);
      case _PhotoAction.remove:
        await runWithFeedback(
          context,
          () => context.read<AuthProvider>().updateProfile(photoUrl: ''),
          success: 'Photo removed',
        );
    }
  }

  Future<void> _pickPhotoFile() async {
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose profile photo',
        type: FileType.image,
      );
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Could not open image picker: $e', error: true);
      }
      return;
    }
    if (files.isEmpty || !mounted) return;

    final file = files.first;
    setState(() => _busyPhoto = true);
    try {
      final length = await file.length();
      if (length != null && length > _maxPhotoBytes) {
        if (mounted) {
          showAppSnack(context, 'Image must be 1 MB or smaller.', error: true);
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        if (mounted) {
          showAppSnack(context, 'Image must be 1 MB or smaller.', error: true);
        }
        return;
      }
      final mime = _imageMime(file.name);
      final dataUri = 'data:$mime;base64,${base64Encode(bytes)}';
      if (!mounted) return;
      await runWithFeedback(
        context,
        () => context.read<AuthProvider>().updateProfile(photoUrl: dataUri),
        success: 'Profile photo updated',
      );
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  Future<void> _enterPhotoUrl(AppUser user) async {
    final auth = context.read<AuthProvider>();
    final nextUrl = await showDialog<String>(
      context: context,
      builder: (_) => _PhotoUrlDialog(
        initialUrl: user.photoUrl.startsWith('http') ? user.photoUrl : '',
      ),
    );

    if (nextUrl != null && mounted) {
      await runWithFeedback(
        context,
        () => auth.updateProfile(photoUrl: nextUrl),
        success: 'Profile photo updated',
      );
    }
  }

  Future<void> _changePassword() async {
    final auth = context.read<AuthProvider>();
    final passwords = await showDialog<({String current, String next})>(
      context: context,
      builder: (_) => const _ChangePasswordDialog(),
    );

    if (passwords != null && mounted) {
      await runWithFeedback(
        context,
        () => auth.changePassword(passwords.current, passwords.next),
        success: 'Password updated',
      );
    }
  }

  static String _imageMime(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser ?? widget.user;

    if (user == null) {
      return const SkeletonCardList(itemCount: 3, scrollable: true);
    }

    final department = auth.activeDepartment ?? user.department;
    final departmentLabel = department == null
        ? 'Not assigned'
        : '${department.name} (${department.code})';

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        children: [
          if (auth.isOffline ||
              (_refreshError != null &&
                  isOfflineErrorMessage(_refreshError))) ...[
            AppOfflineBanner(
              message:
                  _refreshError ??
                  'Offline mode: showing your cached profile details.',
              onRetry: _refresh,
            ),
            const SizedBox(height: AppSpacing.md),
          ] else if (_refreshError != null) ...[
            AppBanner.warning(
              title: 'Refresh failed',
              message: _refreshError!,
              actionLabel: 'Retry',
              onAction: _refresh,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppCard(
            child: Row(
              children: [
                Stack(
                  children: [
                    _ProfileAvatar(
                      name: user.name,
                      photoUrl: user.photoUrl,
                      busy: _busyPhoto,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Material(
                        color: c.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadii.badge,
                          side: BorderSide(
                            color: c.border,
                            width: AppBorders.width,
                          ),
                        ),
                        child: InkWell(
                          key: const Key('profile-edit-photo-avatar'),
                          borderRadius: AppRadii.badge,
                          onTap: _busyPhoto ? null : () => _editPhoto(user),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 14,
                              color: c.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.pageTitle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySecondary,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      StatusBadge.primary(
                        user.systemRole.label,
                        icon: user.systemRole.icon,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          const SectionHeader(title: 'Account'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  key: const Key('profile-edit-name'),
                  leading: const Icon(Icons.person_outline_rounded),
                  title: const Text('Name'),
                  subtitle: Text(user.name),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () => _editName(user),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('profile-edit-photo'),
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Photo'),
                  subtitle: Text(
                    user.photoUrl.isEmpty ? 'No photo set' : 'Custom photo set',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: _busyPhoto ? null : () => _editPhoto(user),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email'),
                  subtitle: Text(user.email),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.apartment_outlined),
                  title: const Text('Department'),
                  subtitle: Text(departmentLabel),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(user.systemRole.icon),
                  title: const Text('Role'),
                  subtitle: Text(user.systemRole.label),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          const SectionHeader(title: 'Security'),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              key: const Key('profile-change-password'),
              leading: const Icon(Icons.lock_outline_rounded),
              title: const Text('Change password'),
              subtitle: const Text('Update your account password'),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: _changePassword,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          const SectionHeader(title: 'Session'),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              key: const Key('profile-logout'),
              leading: Icon(Icons.logout_rounded, color: c.error),
              title: Text(
                'Sign out',
                style: t.bodySemiBold.copyWith(color: c.error),
              ),
              subtitle: const Text('Sign out of your account on this device'),
              onTap: () => confirmLogout(context),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

enum _PhotoAction { pickFile, enterUrl, remove }

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.name,
    required this.photoUrl,
    this.busy = false,
  });

  final String name;
  final String photoUrl;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = AppTypography.of(context);
    Widget fallback = Center(
      child: Text(
        _initials(name),
        style: t.pageTitle.copyWith(color: c.primaryDark),
      ),
    );

    Widget content = fallback;
    if (busy) {
      content = const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    } else if (photoUrl.startsWith('data:image/')) {
      final bytes = _decodeDataUri(photoUrl);
      if (bytes != null) {
        content = Image.memory(
          bytes,
          width: 64,
          height: 64,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        );
      }
    } else if (photoUrl.startsWith('http://') ||
        photoUrl.startsWith('https://')) {
      content = Image.network(
        photoUrl,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    return Container(
      width: 64,
      height: 64,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.primarySubtle,
        borderRadius: AppRadii.card,
        border: Border.all(color: c.primaryBorder, width: AppBorders.width),
      ),
      child: content,
    );
  }

  static Uint8List? _decodeDataUri(String uri) {
    try {
      return UriData.parse(uri).contentAsBytes();
    } catch (_) {
      return null;
    }
  }

  static String _initials(String raw) {
    final cleaned = raw
        .replaceAll(
          RegExp(r'^(Dr\.|Prof\.|Engr\.)\s*', caseSensitive: false),
          '',
        )
        .trim();
    final parts = cleaned
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return AlertDialog(
      title: const Text('Edit name'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: TextFormField(
            key: const Key('edit-name-input'),
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: t.body,
            validator: (v) => Validators.required(v, 'Name'),
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Full name',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('edit-name-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _PhotoUrlDialog extends StatefulWidget {
  const _PhotoUrlDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_PhotoUrlDialog> createState() => _PhotoUrlDialogState();
}

class _PhotoUrlDialogState extends State<_PhotoUrlDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialUrl,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTypography.of(context);
    return AlertDialog(
      title: const Text('Photo URL'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: TextFormField(
            key: const Key('edit-photo-url-input'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            style: t.body,
            validator: (v) {
              final s = v?.trim() ?? '';
              if (s.isEmpty) return 'Image URL is required';
              final uri = Uri.tryParse(s);
              if (uri == null ||
                  !uri.hasAbsolutePath ||
                  (uri.scheme != 'https' && uri.scheme != 'http')) {
                return 'Enter a valid http or https URL';
              }
              return null;
            },
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Image URL',
              hintText: 'https://example.edu/avatar.jpg',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('edit-photo-url-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, (current: _current.text, next: _next.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PasswordField(
                fieldKey: const Key('change-pass-current'),
                controller: _current,
                label: 'Current password',
                validator: Validators.password,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.md),
              PasswordField(
                fieldKey: const Key('change-pass-next'),
                controller: _next,
                label: 'New password',
                validator: Validators.password,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.md),
              PasswordField(
                fieldKey: const Key('change-pass-confirm'),
                controller: _confirm,
                label: 'Confirm new password',
                validator: (v) {
                  final base = Validators.password(v);
                  if (base != null) return base;
                  return v != _next.text ? 'Passwords do not match' : null;
                },
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('change-pass-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _submit,
          child: const Text('Update'),
        ),
      ],
    );
  }
}
