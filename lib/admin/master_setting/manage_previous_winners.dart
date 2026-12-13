import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/database.dart';

/// Admin screen for managing the PreviousWinners Firestore collection.
/// Allows setting Name and Image URL for King, Queen, Prince, Princess.
class ManagePreviousWinners extends StatefulWidget {
  const ManagePreviousWinners({super.key});

  @override
  State<ManagePreviousWinners> createState() => _ManagePreviousWinnersState();
}

class _ManagePreviousWinnersState extends State<ManagePreviousWinners> {
  static const _roles = ['King', 'Queen', 'Prince', 'Princess'];

  final Map<String, TextEditingController> _nameCtrl = {};
  final Map<String, TextEditingController> _imageCtrl = {};
  final Map<String, bool> _saving = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    for (final role in _roles) {
      _nameCtrl[role] = TextEditingController();
      _imageCtrl[role] = TextEditingController();
      _saving[role] = false;
    }
    _loadAll();
  }

  @override
  void dispose() {
    for (final c in [..._nameCtrl.values, ..._imageCtrl.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAll() async {
    final futures = _roles.map((role) async {
      final data = await DatabaseMethods().getPreviousWinner(role);
      if (data != null) {
        _nameCtrl[role]!.text = data['Name'] ?? '';
        _imageCtrl[role]!.text = data['Image'] ?? '';
      }
    });
    await Future.wait(futures);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save(String role) async {
    final name = _nameCtrl[role]!.text.trim();
    final image = _imageCtrl[role]!.text.trim();

    if (name.isEmpty) {
      _snack('Name cannot be empty.', error: true);
      return;
    }

    setState(() => _saving[role] = true);
    try {
      await DatabaseMethods().setPreviousWinner(role, name, image);
      _snack('$role winner saved!');
    } catch (e) {
      _snack('Error saving $role: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving[role] = false);
    }
  }

  Future<void> _delete(String role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Clear $role winner?'),
        content: const Text('This will remove the previous winner entry.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _saving[role] = true);
    try {
      await DatabaseMethods().deletePreviousWinner(role);
      _nameCtrl[role]!.clear();
      _imageCtrl[role]!.clear();
      _snack('$role winner cleared.');
    } catch (e) {
      _snack('Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving[role] = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: TextStyle(color: error ? Colors.redAccent : Colors.green)),
    ));
  }

  Widget _roleCard(String role) {
    final isSaving = _saving[role] ?? false;
    final previewUrl = _imageCtrl[role]!.text.trim();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(role,
                      style: const TextStyle(
                          color: Colors.amber,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
                ),
                const Spacer(),
                if (isSaving)
                  const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
            const SizedBox(height: 14),

            // Image preview
            if (previewUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  previewUrl,
                  height: 140,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 80,
                    color: Colors.grey.shade200,
                    child: const Center(
                        child: Text('Invalid image URL',
                            style: TextStyle(color: Colors.grey))),
                  ),
                ),
              ),
            const SizedBox(height: 10),

            // Name field
            TextFormField(
              controller: _nameCtrl[role],
              decoration: InputDecoration(
                labelText: 'Winner Name',
                prefixIcon: const Icon(Icons.person_outline),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 10),

            // Image URL field
            TextFormField(
              controller: _imageCtrl[role],
              decoration: InputDecoration(
                labelText: 'Image URL',
                hintText: 'https://res.cloudinary.com/…',
                prefixIcon: const Icon(Icons.image_outlined),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isSaving ? null : () => _save(role),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.save, color: Colors.white),
                    label: const Text('Save',
                        style: TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: isSaving ? null : () => _delete(role),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_outlined,
              color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: const Text(
          'Previous Winners',
          style: TextStyle(
              color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    'Set last year\'s winners. These appear on the home screen.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ..._roles.map(_roleCard),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
