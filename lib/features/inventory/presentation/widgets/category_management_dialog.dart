/// Category & Sub-Category Hierarchical Management Dialog.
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

class CategoryManagementDialog extends ConsumerStatefulWidget {
  const CategoryManagementDialog({super.key});

  @override
  ConsumerState<CategoryManagementDialog> createState() => _CategoryManagementDialogState();
}

class _CategoryManagementDialogState extends ConsumerState<CategoryManagementDialog> {
  final _catNameCtrl = TextEditingController();
  final _subCatNameCtrl = TextEditingController();
  int? _selectedCatForSub;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _catNameCtrl.dispose();
    _subCatNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _addCategory() async {
    final name = _catNameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Category name is required.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final useCase = ref.read(createCategoryUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      name: name,
      createdBy: createdBy,
    );

    if (!mounted) return;
    res.fold(
      onSuccess: (_) {
        _catNameCtrl.clear();
        ref.invalidate(inventoryCategoriesProvider);
        setState(() => _isSaving = false);
      },
      onFailure: (f) => setState(() {
        _isSaving = false;
        _errorMessage = f.message;
      }),
    );
  }

  Future<void> _addSubCategory() async {
    final name = _subCatNameCtrl.text.trim();
    if (_selectedCatForSub == null) {
      setState(() => _errorMessage = 'Please select a parent Category first.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Sub-Category name is required.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final useCase = ref.read(createSubCategoryUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      categoryId: _selectedCatForSub!,
      name: name,
      createdBy: createdBy,
    );

    if (!mounted) return;
    res.fold(
      onSuccess: (_) {
        _subCatNameCtrl.clear();
        ref.invalidate(allSubCategoriesProvider);
        setState(() => _isSaving = false);
      },
      onFailure: (f) => setState(() {
        _isSaving = false;
        _errorMessage = f.message;
      }),
    );
  }

  Future<void> _deleteCategory(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text('Are you sure you want to delete category "$name"?'),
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

    final useCase = ref.read(deleteCategoryUseCaseProvider);
    final res = await useCase(userPermissions: userPermissions, id: id);

    if (!mounted) return;
    res.fold(
      onSuccess: (_) {
        ref.invalidate(inventoryCategoriesProvider);
        ref.invalidate(allSubCategoriesProvider);
      },
      onFailure: (f) => setState(() => _errorMessage = f.message),
    );
  }

  Future<void> _deleteSubCategory(int id, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Sub-Category'),
        content: Text('Are you sure you want to delete sub-category "$name"?'),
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

    final useCase = ref.read(deleteSubCategoryUseCaseProvider);
    final res = await useCase(userPermissions: userPermissions, id: id);

    if (!mounted) return;
    res.fold(
      onSuccess: (_) => ref.invalidate(allSubCategoriesProvider),
      onFailure: (f) => setState(() => _errorMessage = f.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(inventoryCategoriesProvider);
    final allSubsAsync = ref.watch(allSubCategoriesProvider);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 750, maxHeight: 700),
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
                      const Icon(Icons.category_outlined, color: AppColors.accent, size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'Categories & Sub-Categories Hierarchy',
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

              // Creation Row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Add Category Box
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.subCardBg(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('1. Add Main Category', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          const SizedBox(height: 8),
                          AppTextField(
                            controller: _catNameCtrl,
                            label: 'Category Name',
                            hint: 'e.g. Uniforms, Syllabus Books',
                          ),
                          const SizedBox(height: 8),
                          PrimaryButton(
                            label: 'Create Category',
                            icon: Icons.add,
                            isLoading: _isSaving,
                            onPressed: _addCategory,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Add Sub-Category Box
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.subCardBg(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('2. Add Sub-Category', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          const SizedBox(height: 8),
                          categoriesAsync.when(
                            data: (categories) => DropdownButtonFormField<int>(
                              value: _selectedCatForSub ?? (categories.isNotEmpty ? categories.first.id : null),
                              decoration: const InputDecoration(
                                labelText: 'Select Parent Category',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: categories
                                  .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                                  .toList(),
                              onChanged: (id) => setState(() => _selectedCatForSub = id),
                            ),
                            loading: () => const LinearProgressIndicator(),
                            error: (err, _) => Text('Error: $err'),
                          ),
                          const SizedBox(height: 8),
                          AppTextField(
                            controller: _subCatNameCtrl,
                            label: 'Sub-Category Name',
                            hint: 'e.g. Matric 9th, Summer Polo',
                          ),
                          const SizedBox(height: 8),
                          PrimaryButton(
                            label: 'Add Sub-Category',
                            icon: Icons.subdirectory_arrow_right,
                            isLoading: _isSaving,
                            onPressed: _addSubCategory,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              const Text('Category Hierarchy Tree', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              const SizedBox(height: 8),

              Expanded(
                child: categoriesAsync.when(
                  data: (categories) {
                    if (categories.isEmpty) {
                      return const Center(child: Text('No categories created yet.'));
                    }

                    return allSubsAsync.when(
                      data: (subs) {
                        return ListView.builder(
                          itemCount: categories.length,
                          itemBuilder: (ctx, idx) {
                            final cat = categories[idx];
                            final catSubs = subs.where((s) => s.categoryId == cat.id).toList();

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(color: AppColors.borderCol(context)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ExpansionTile(
                                leading: const Icon(Icons.folder_outlined, color: AppColors.accent),
                                title: Text(cat.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text('${catSubs.length} sub-categories'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                                      tooltip: 'Delete Category',
                                      onPressed: () => _deleteCategory(cat.id, cat.name),
                                    ),
                                    const Icon(Icons.expand_more),
                                  ],
                                ),
                                children: [
                                  if (catSubs.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Text(
                                        'No sub-categories yet under this category.',
                                        style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
                                      ),
                                    )
                                  else
                                    ...catSubs.map((s) => ListTile(
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 0),
                                          leading: const Icon(Icons.subdirectory_arrow_right, size: 18, color: Colors.grey),
                                          title: Text(s.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                          trailing: IconButton(
                                            icon: const Icon(Icons.close, size: 18, color: AppColors.error),
                                            tooltip: 'Delete Sub-Category',
                                            onPressed: () => _deleteSubCategory(s.id, s.name),
                                          ),
                                        )),
                                ],
                              ),
                            );
                          },
                        );
                      },
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(child: Text('Error loading sub-categories: $err')),
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Error loading categories: $err')),
                ),
              ),

              const SizedBox(height: 12),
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
