import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(MaterialApp(
  debugShowCheckedModeBanner: false,
  title: 'EnvEditor',
  theme: ThemeData(colorSchemeSeed: const Color(0xFF9C27B0), useMaterial3: true),
  home: const EnvEditorApp(),
));

class EnvEditorApp extends StatefulWidget {
  const EnvEditorApp({super.key});
  @override
  State<EnvEditorApp> createState() => _EnvEditorAppState();
}

class _EnvEditorAppState extends State<EnvEditorApp> {
  final Map<String, String> _envVars = {};
  final Map<String, String> _originalVars = {};
  final _searchController = TextEditingController();
  String _searchQuery = '';
  int _tabIndex = 0;
  List<String> _pathEntries = [];
  final _newPathController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadEnvVars();
  }

  void _loadEnvVars() {
    final env = Map<String, String>.from(Platform.environment);
    setState(() {
      _envVars.clear();
      _envVars.addAll(env);
      _originalVars.clear();
      _originalVars.addAll(env);
      _pathEntries = (env['PATH'] ?? '').split(':').where((e) => e.isNotEmpty).toList();
    });
  }

  List<MapEntry<String, String>> get _filteredEntries {
    final entries = _envVars.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    if (_searchQuery.isEmpty) return entries;
    final q = _searchQuery.toLowerCase();
    return entries.where((e) =>
      e.key.toLowerCase().contains(q) || e.value.toLowerCase().contains(q)
    ).toList();
  }

  Future<void> _copyToPbcopy(String text) async {
    try {
      final proc = await Process.start('pbcopy', []);
      proc.stdin.write(text);
      await proc.stdin.close();
      await proc.exitCode;
      if (proc.exitCode == 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Copied to clipboard via pbcopy'), duration: Duration(seconds: 1)),
          );
        }
      }
    } catch (e) {
      // Fallback to Flutter clipboard
      Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied to clipboard'), duration: Duration(seconds: 1)),
        );
      }
    }
  }

  void _editVar(String key) {
    final controller = TextEditingController(text: _envVars[key] ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit: $key'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Enter value',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              setState(() => _envVars[key] = controller.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _addVar() {
    final keyController = TextEditingController();
    final valueController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Environment Variable'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: keyController,
              decoration: const InputDecoration(
                labelText: 'Variable Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: valueController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Value',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final key = keyController.text.trim();
              if (key.isNotEmpty) {
                setState(() => _envVars[key] = valueController.text);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _deleteVar(String key) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text('Delete environment variable "$key"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              setState(() => _envVars.remove(key));
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportToClipboard() async {
    final buffer = StringBuffer();
    for (final entry in _envVars.entries.toList()..sort((a, b) => a.key.compareTo(b.key))) {
      buffer.writeln('export ${entry.key}="${entry.value}"');
    }
    await _copyToPbcopy(buffer.toString());
  }

  Future<void> _exportChangesToClipboard() async {
    final buffer = StringBuffer();
    final changed = <String>[];
    final added = <String>[];
    final removed = <String>[];

    for (final e in _envVars.entries) {
      if (!_originalVars.containsKey(e.key)) {
        added.add(e.key);
      } else if (_originalVars[e.key] != e.value) {
        changed.add(e.key);
      }
    }
    for (final e in _originalVars.entries) {
      if (!_envVars.containsKey(e.key)) {
        removed.add(e.key);
      }
    }

    if (changed.isEmpty && added.isEmpty && removed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No changes'), duration: Duration(seconds: 1)),
      );
      return;
    }

    buffer.writeln('# Environment Variable Changes');
    if (changed.isNotEmpty) {
      buffer.writeln('\n# Modified:');
      for (final k in changed) {
        buffer.writeln('export $k="${_envVars[k]}"');
      }
    }
    if (added.isNotEmpty) {
      buffer.writeln('\n# Added:');
      for (final k in added) {
        buffer.writeln('export $k="${_envVars[k]}"');
      }
    }
    if (removed.isNotEmpty) {
      buffer.writeln('\n# Removed:');
      for (final k in removed) {
        buffer.writeln('unset $k');
      }
    }

    await _copyToPbcopy(buffer.toString());
  }

  void _addPathEntry() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add PATH Entry'),
        content: TextField(
          controller: _newPathController,
          decoration: const InputDecoration(
            labelText: 'Path',
            hintText: '/usr/local/bin',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final path = _newPathController.text.trim();
              if (path.isNotEmpty && !_pathEntries.contains(path)) {
                setState(() {
                  _pathEntries.add(path);
                  _envVars['PATH'] = _pathEntries.join(':');
                });
              }
              _newPathController.clear();
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _removePathEntry(int index) {
    setState(() {
      _pathEntries.removeAt(index);
      _envVars['PATH'] = _pathEntries.join(':');
    });
  }

  void _movePathEntry(int index, int direction) {
    final newIndex = index + direction;
    if (newIndex < 0 || newIndex >= _pathEntries.length) return;
    setState(() {
      final item = _pathEntries.removeAt(index);
      _pathEntries.insert(newIndex, item);
      _envVars['PATH'] = _pathEntries.join(':');
    });
  }

  void _resetVar(String key) {
    if (_originalVars.containsKey(key)) {
      setState(() => _envVars[key] = _originalVars[key]!);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _newPathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Environment Variables Editor'),
          backgroundColor: const Color(0xFF9C27B0),
          foregroundColor: Colors.white,
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _loadEnvVars, tooltip: 'Reload'),
            IconButton(icon: const Icon(Icons.copy), onPressed: () => _exportToClipboard(), tooltip: 'Copy All'),
            IconButton(icon: const Icon(Icons.save), onPressed: () => _exportChangesToClipboard(), tooltip: 'Copy Changes'),
          ],
          bottom: TabBar(
            onTap: (i) => setState(() => _tabIndex = i),
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(icon: Icon(Icons.list), text: 'All Vars'),
              Tab(icon: Icon(Icons.route), text: 'PATH Editor'),
              Tab(icon: Icon(Icons.compare_arrows), text: 'Changes'),
            ],
          ),
        ),
        body: _tabIndex == 0 ? _buildEnvListTab() : _tabIndex == 1 ? _buildPathTab() : _buildChangesTab(),
        floatingActionButton: _tabIndex == 0 ? FloatingActionButton(
          onPressed: _addVar,
          backgroundColor: const Color(0xFF9C27B0),
          foregroundColor: Colors.white,
          child: const Icon(Icons.add),
        ) : null,
      ),
    );
  }

  Widget _buildEnvListTab() {
    final entries = _filteredEntries;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search variable name or value...',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text('${_envVars.length} variables', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              if (_searchQuery.isNotEmpty) Text(' (filtered: ${entries.length})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final e = entries[index];
              final isModified = _originalVars[e.key] != e.value;
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: ListTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(e.key, style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: isModified ? const Color(0xFF9C27B0) : null,
                      ))),
                      if (isModified) Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF9C27B0).withAlpha(25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('Modified', style: TextStyle(fontSize: 10, color: Color(0xFF9C27B0))),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    e.value.length > 120 ? '${e.value.substring(0, 120)}...' : e.value,
                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copyToPbcopy('export ${e.key}="${e.value}"'),
                        tooltip: 'Copy export command',
                      ),
                      if (isModified) IconButton(
                        icon: const Icon(Icons.undo, size: 18),
                        onPressed: () => _resetVar(e.key),
                        tooltip: 'Reset',
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, size: 18),
                        onPressed: () => _editVar(e.key),
                        tooltip: 'Edit',
                      ),
                    ],
                  ),
                  onTap: () => _editVar(e.key),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPathTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.route, color: Color(0xFF9C27B0)),
              const SizedBox(width: 8),
              Text('PATH (${_pathEntries.length} entries)', style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _addPathEntry,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF9C27B0),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _pathEntries.isEmpty
              ? const Center(child: Text('PATH is empty'))
              : ListView.builder(
                  itemCount: _pathEntries.length,
                  itemBuilder: (context, index) {
                    final path = _pathEntries[index];
                    final exists = Directory(path).existsSync();
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: exists ? const Color(0xFF4CAF50) : const Color(0xFFF44336),
                          radius: 14,
                          child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                        ),
                        title: Text(path, style: const TextStyle(fontSize: 13, fontFamily: 'monospace')),
                        subtitle: Text(
                          exists ? 'Directory exists' : 'Directory missing',
                          style: TextStyle(fontSize: 11, color: exists ? const Color(0xFF4CAF50) : const Color(0xFFF44336)),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_upward, size: 18),
                              onPressed: index > 0 ? () => _movePathEntry(index, -1) : null,
                              tooltip: 'Move up',
                            ),
                            IconButton(
                              icon: const Icon(Icons.arrow_downward, size: 18),
                              onPressed: index < _pathEntries.length - 1 ? () => _movePathEntry(index, 1) : null,
                              tooltip: 'Move down',
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy, size: 18),
                              onPressed: () => _copyToPbcopy(path),
                              tooltip: 'Copy path',
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                              onPressed: () => _removePathEntry(index),
                              tooltip: 'Remove',
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildChangesTab() {
    final changed = <MapEntry<String, _ChangeInfo>>[];
    final added = <String>[];
    final removed = <String>[];

    for (final e in _envVars.entries) {
      if (!_originalVars.containsKey(e.key)) {
        added.add(e.key);
      } else if (_originalVars[e.key] != e.value) {
        changed.add(MapEntry(e.key, _ChangeInfo(_originalVars[e.key]!, e.value)));
      }
    }
    for (final e in _originalVars.entries) {
      if (!_envVars.containsKey(e.key)) {
        removed.add(e.key);
      }
    }

    if (changed.isEmpty && added.isEmpty && removed.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text('No changes', style: TextStyle(fontSize: 16, color: Colors.grey[400])),
            const SizedBox(height: 8),
            const Text('Edit environment variables to see changes here', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (changed.isNotEmpty) ...[
          const Text('Modified Variables', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFF9800))),
          const SizedBox(height: 8),
          ...changed.map((e) => Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(4)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Old:', style: TextStyle(fontSize: 10, color: Colors.grey[600])),
                        Text(e.value.old, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', decoration: TextDecoration.lineThrough)),
                        const SizedBox(height: 4),
                        Text('New:', style: TextStyle(fontSize: 10, color: Colors.grey[600])),
                        Text(e.value.newVal, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Color(0xFF2E7D32))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )),
          const SizedBox(height: 16),
        ],
        if (added.isNotEmpty) ...[
          const Text('Added Variables', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4CAF50))),
          const SizedBox(height: 8),
          ...added.map((k) => Card(
            child: ListTile(
              leading: const Icon(Icons.add_circle, color: Color(0xFF4CAF50)),
              title: Text(k, style: const TextStyle(fontSize: 13)),
              subtitle: Text(_envVars[k] ?? '', style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
            ),
          )),
          const SizedBox(height: 16),
        ],
        if (removed.isNotEmpty) ...[
          const Text('Removed Variables', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF44336))),
          const SizedBox(height: 8),
          ...removed.map((k) => Card(
            child: ListTile(
              leading: const Icon(Icons.remove_circle, color: Color(0xFFF44336)),
              title: Text(k, style: const TextStyle(fontSize: 13)),
              subtitle: Text(_originalVars[k] ?? '', style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
              trailing: TextButton(
                onPressed: () => setState(() => _envVars[k] = _originalVars[k]!),
                child: const Text('Restore'),
              ),
            ),
          )),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _exportChangesToClipboard(),
            icon: const Icon(Icons.copy),
            label: const Text('Copy Change Commands'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF9C27B0),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChangeInfo {
  final String old;
  final String newVal;
  const _ChangeInfo(this.old, this.newVal);
}
