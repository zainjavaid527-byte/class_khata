/// Brand Management Dialog (Add/View/Delete Brands).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/inventory_providers.dart';

class BrandManagementDialog extends ConsumerStatefulWidget {
  const BrandManagementDialog({super.key});

  @override
  ConsumerState<BrandManagementDialog> createState() => _BrandManagementDialogState();
}

class _BrandManagementDialogState extends ConsumerState<BrandManagementDialog> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _isAdding = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _addBrand() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Brand name is required.');
      return;
    }

    setState(() {
      _isAdding = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final useCase = ref.read(createBrandUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      name: name,
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      createdBy: createdBy,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        _nameCtrl.clear();
        _descCtrl.clear();
        ref.invalidate(brandsProvider);
        setState(() => _isAdding = false);
      },
      onFailure: (f) => setState(() {
        _isAdding = false;
        _errorMessage = f.message;
      }),
    );
  }

  Future<void> _deleteBrand(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Brand'),
        content: Text('Are you sure you want to delete brand "$name"? Items linked to this brand will remain intact.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();

    final useCase = ref.read(deleteBrandUseCaseProvider);
    final res = await useCase(userPermissions: userPermissions, id: id);

    if (!mounted) return;
    res.fold(
      onSuccess: (_) => ref.invalidate(brandsProvider),
      onFailure: (f) => setState(() => _errorMessage = f.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brandsAsync = ref.watch(brandsProvider);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 650),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.verified_outlined, color: AppColors.accent, size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'Brands & Manufacturers',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.headingCol(context),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_errorMessage != null) ...[
                ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 12),
              ],

              // Quick Add Section
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.subCardBg(context),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Add New Brand', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: AppTextField(
                            controller: _nameCtrl,
                            label: 'Brand Name *',
                            hint: 'e.g. Oxford, Dollar, Piano',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: AppTextField(
                            controller: _descCtrl,
                            label: 'Description / Notes',
                            hint: 'Optional notes',
                          ),
                        ),
                        const SizedBox(width: 10),
                        PrimaryButton(
                          label: 'Add',
                          icon: Icons.add,
                          isLoading: _isAdding,
                          onPressed: _addBrand,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const Text('Registered Brands', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              const SizedBox(height: 8),

              Expanded(
                child: brandsAsync.when(
                  data: (brands) {
                    if (brands.isEmpty) {
                      return const Center(child: Text('No brands registered yet.'));
                    }
                    return ListView.separated(
                      itemCount: brands.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final b = brands[idx];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.accent.withOpacity(0.12),
                            child: Text(
                              b.name.isNotEmpty ? b.name[0].toUpperCase() : 'B',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.accent),
                            ),
                          ),
                          title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: b.description != null ? Text(b.description!) : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                            tooltip: 'Delete Brand',
                            onPressed: () => _deleteBrand(b.id, b.name),
                          ),
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Error: $err')),
                ),
              ),

              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
