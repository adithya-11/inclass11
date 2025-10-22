import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  // Open boxes
  await Hive.openBox('folders'); // stores Map<String,dynamic> for each folder
  await Hive.openBox('cards'); // stores Map<String,dynamic> for each card
  await _prepopulateIfNeeded();
  runApp(const CardOrganizerApp());
}

Future<void> _prepopulateIfNeeded() async {
  final foldersBox = Hive.box('folders');
  final cardsBox = Hive.box('cards');

  if (foldersBox.isEmpty) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final suits = ['Hearts', 'Spades', 'Diamonds', 'Clubs'];

    for (final s in suits) {
      await foldersBox.add({
        'name': s,
        'created_at': timestamp,
      });
    }

    for (final suit in suits) {
      for (int rank = 1; rank <= 13; rank++) {
        final name = _rankToName(rank) + ' of ' + suit;
        await cardsBox.add({
          'name': name,
          'rank': rank,
          'suit': suit,
          'image': null,
          'folder_key': null,
          'created_at': timestamp,
        });
      }
    }
  }
}

class CardOrganizerApp extends StatelessWidget {
  const CardOrganizerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Blue & Gold theme + dark mode
    final lightPrimary = Colors.blue.shade800;
    final lightGold = Colors.amber.shade600;
    final darkPrimary = Colors.blue.shade200;
    final darkGold = Colors.amber.shade300;

    return MaterialApp(
      title: 'Card Organizer',
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: lightPrimary,
        colorScheme: ColorScheme.light(
          primary: lightPrimary,
          onPrimary: Colors.white,
          secondary: lightGold,
          onSecondary: Colors.black,
          primaryContainer: Colors.blue.shade50,
          secondaryContainer: Colors.amber.shade50,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: lightPrimary,
          foregroundColor: Colors.white,
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: lightGold,
          foregroundColor: Colors.black,
        ),
        // removed cardTheme assignment for broad SDK compatibility
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.dark(
          primary: darkPrimary,
          onPrimary: Colors.black,
          secondary: darkGold,
          onSecondary: Colors.black,
          primaryContainer: Colors.blueGrey.shade800,
          secondaryContainer: Colors.blueGrey.shade900,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.blueGrey.shade900,
          foregroundColor: darkGold,
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: darkGold,
          foregroundColor: Colors.black,
        ),
        // removed cardTheme assignment for broad SDK compatibility
      ),
      home: FoldersScreen(), // not const because widget has no const constructor
    );
  }
}

String _rankToName(int rank) {
  if (rank == 1) return 'Ace';
  if (rank == 11) return 'Jack';
  if (rank == 12) return 'Queen';
  if (rank == 13) return 'King';
  return rank.toString();
}

String _suitEmoji(String suit) {
  switch (suit.toLowerCase()) {
    case 'hearts':
      return '♥';
    case 'spades':
      return '♠';
    case 'diamonds':
      return '♦';
    case 'clubs':
      return '♣';
    default:
      return '🂠';
  }
}

class HiveRepo {
  static final _folders = Hive.box('folders');
  static final _cards = Hive.box('cards');

  // Folders
  static List<MapEntry<dynamic, Map>> getAllFolders() {
    // return list of map entries: key -> Map
    return _folders.toMap().entries
        .map((e) => MapEntry(e.key, Map<String, dynamic>.from(e.value)))
        .toList(growable: false);
  }

  static Future<int> createFolder(String name) async {
    // prevent duplicates (case-insensitive)
    final exists = _folders.values.any((v) => (v['name'] as String).toLowerCase() == name.toLowerCase());
    if (exists) throw Exception('Folder with same name exists');
    return await _folders.add({'name': name, 'created_at': DateTime.now().millisecondsSinceEpoch});
  }

  static Future<void> updateFolder(dynamic key, String newName) async {
    final old = _folders.get(key);
    final created = (old != null && old['created_at'] != null) ? old['created_at'] : DateTime.now().millisecondsSinceEpoch;
    await _folders.put(key, {'name': newName, 'created_at': created});
  }

  static Future<void> deleteFolder(dynamic key) async {
    // Unassign cards pointing to this folder
    final cardsMap = _cards.toMap();
    for (final entry in cardsMap.entries) {
      final c = Map<String, dynamic>.from(entry.value);
      if (c['folder_key'] == key) {
        c['folder_key'] = null;
        await _cards.put(entry.key, c);
      }
    }
    await _folders.delete(key);
  }

  static Future<int> folderCount(dynamic folderKey) async {
    final cardsMap = _cards.toMap();
    int cnt = 0;
    for (final e in cardsMap.entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (c['folder_key'] == folderKey) cnt++;
    }
    return cnt;
  }

  static Future<Map?> folderByKey(dynamic key) async {
    final v = _folders.get(key);
    if (v == null) return null;
    return Map<String, dynamic>.from(v);
  }

  // Cards
  static List<MapEntry<dynamic, Map>> getCardsByFolderKey(dynamic folderKey) {
    final m = _cards.toMap();
    final list = <MapEntry<dynamic, Map>>[];
    for (final e in m.entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (folderKey == null) {
        if (c['folder_key'] == null) list.add(MapEntry(e.key, c));
      } else {
        if (c['folder_key'] == folderKey) list.add(MapEntry(e.key, c));
      }
    }
    list.sort((a, b) => (a.value['rank'] as int).compareTo(b.value['rank'] as int));
    return list;
  }

  static List<MapEntry<dynamic, Map>> getUnassignedCards() {
    final m = _cards.toMap();
    final list = <MapEntry<dynamic, Map>>[];
    for (final e in m.entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (c['folder_key'] == null) list.add(MapEntry(e.key, c));
    }
    list.sort((a, b) {
      final sa = a.value['suit'] as String;
      final sb = b.value['suit'] as String;
      final cmp = sa.compareTo(sb);
      if (cmp != 0) return cmp;
      return (a.value['rank'] as int).compareTo(b.value['rank'] as int);
    });
    return list;
  }

  static Future<void> addCardToFolder(dynamic cardKey, dynamic folderKey) async {
    final c = Map<String, dynamic>.from(_cards.get(cardKey));
    c['folder_key'] = folderKey;
    await _cards.put(cardKey, c);
  }

  static Future<void> updateCard(dynamic cardKey, Map<String, dynamic> newData) async {
    await _cards.put(cardKey, newData);
  }

  static Future<void> deleteCard(dynamic cardKey) async {
    await _cards.delete(cardKey);
  }

  static Future<Map?> getCardByKey(dynamic key) async {
    final v = _cards.get(key);
    if (v == null) return null;
    return Map<String, dynamic>.from(v);
  }
}

class FoldersScreen extends StatefulWidget {
  @override
  _FoldersScreenState createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
  bool loading = false;

  Future<void> _refresh() async {
    setState(() {}); // boxes are reactive but we rebuild to update counts
  }

  Future<void> _createFolderDialog() async {
    final controller = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Create Folder'),
        content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text('Create')),
        ],
      ),
    );

    if (res != null && res.isNotEmpty) {
      try {
        await HiveRepo.createFolder(res);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Folder created'), backgroundColor: Theme.of(context).colorScheme.secondary));
        setState(() {});
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final folders = HiveRepo.getAllFolders(); // list of MapEntry(key, map)
    return Scaffold(
      appBar: AppBar(
        title: Text('Folders'),
        actions: [
          IconButton(onPressed: _createFolderDialog, icon: Icon(Icons.create_new_folder)),
          IconButton(onPressed: _refresh, icon: Icon(Icons.refresh)),
        ],
      ),
      body: folders.isEmpty
          ? Center(child: Text('No folders'))
          : Padding(
              padding: const EdgeInsets.all(8.0),
              child: GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: folders.map((entry) {
                  final key = entry.key;
                  final folder = entry.value;
                  return FutureBuilder<int>(
                      future: HiveRepo.folderCount(key),
                      builder: (context, snap) {
                        final count = snap.data ?? 0;
                        // preview: get first card of this folder
                        final previewList = HiveRepo.getCardsByFolderKey(key);
                        Map? previewMap;
                        if (previewList.isNotEmpty) previewMap = previewList.first.value;
                        return GestureDetector(
                          onTap: () async {
                            await Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => CardsScreen(folderKey: key, folderMap: folder)));
                            setState(() {});
                          },
                          child: Card(
                            child: Column(
                              children: [
                                Expanded(
                                  child: Container(
                                    color: Theme.of(context).colorScheme.primaryContainer,
                                    child: Center(
                                      child: previewMap != null
                                          ? Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(_suitEmoji((previewMap['suit'] ?? folder['name']) as String),
                                                    style: TextStyle(fontSize: 44, color: Theme.of(context).colorScheme.primary)),
                                                SizedBox(height: 6),
                                                Text((previewMap['name'] ?? ''), textAlign: TextAlign.center),
                                              ],
                                            )
                                          : Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(_suitEmoji(folder['name'] as String),
                                                    style: TextStyle(fontSize: 44, color: Theme.of(context).colorScheme.primary)),
                                                SizedBox(height: 6),
                                                Text('No cards'),
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                                ListTile(
                                  dense: true,
                                  title: Text(folder['name'] as String,
                                      style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
                                  trailing: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: count >= 6 ? Colors.redAccent : Theme.of(context).colorScheme.secondary,
                                    child: Text('$count', style: TextStyle(color: Colors.white)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      });
                }).toList(),
              ),
            ),
    );
  }
}

/* -------------------------
   UI: Cards Screen for a folder
   ------------------------- */

class CardsScreen extends StatefulWidget {
  final dynamic folderKey;
  final Map folderMap; // { 'name':..., 'created_at':... }

  CardsScreen({required this.folderKey, required this.folderMap});

  @override
  _CardsScreenState createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  List<MapEntry<dynamic, Map>> cards = [];
  int folderCount = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    cards = HiveRepo.getCardsByFolderKey(widget.folderKey);
    folderCount = await HiveRepo.folderCount(widget.folderKey);
    setState(() => loading = false);
  }

  Future<void> _showAddCardSheet() async {
    // show unassigned cards
    final unassigned = HiveRepo.getUnassignedCards();
    if (unassigned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No unassigned cards available')));
      return;
    }

    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) {
          return Container(
            padding: EdgeInsets.all(12),
            height: MediaQuery.of(ctx).size.height * 0.75,
            child: Column(
              children: [
                Text('Select card to add to ${widget.folderMap['name']}', style: TextStyle(fontSize: 18)),
                SizedBox(height: 8),
                Expanded(
                  child: GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, childAspectRatio: 0.7),
                      itemCount: unassigned.length,
                      itemBuilder: (context, i) {
                        final e = unassigned[i];
                        final c = e.value;
                        return GestureDetector(
                          onTap: () async {
                            Navigator.pop(ctx);
                            await _tryAddCardToFolder(e.key, c);
                          },
                          child: Card(
                            child: Column(
                              children: [
                                Expanded(child: Center(child: Text(_suitEmoji(c['suit'] as String), style: TextStyle(fontSize: 36, color: Theme.of(context).colorScheme.primary)))),
                                Padding(
                                  padding: const EdgeInsets.all(4.0),
                                  child: Text(c['name'] ?? '', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                                )
                              ],
                            ),
                          ),
                        );
                      }),
                )
              ],
            ),
          );
        });
    await _load();
  }

  Future<void> _tryAddCardToFolder(dynamic cardKey, Map c) async {
    final cnt = await HiveRepo.folderCount(widget.folderKey);
    if (cnt >= 6) {
      await showDialog(
          context: context,
          builder: (_) => AlertDialog(
                title: Text('Folder Full'),
                content: Text('This folder can only hold 6 cards.'),
                actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('OK'))],
              ));
      return;
    }
    await HiveRepo.addCardToFolder(cardKey, widget.folderKey);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${c['name']} added to ${widget.folderMap['name']}'), backgroundColor: Theme.of(context).colorScheme.secondary));
    await _load();
  }

  Future<void> _confirmDelete(dynamic cardKey, Map card) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('Delete Card'),
              content: Text('Delete ${card['name']} permanently?'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel')),
                ElevatedButton(onPressed: () => Navigator.pop(context, true), child: Text('Delete')),
              ],
            ));
    if (ok ?? false) {
      await HiveRepo.deleteCard(cardKey);
      await _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${card['name']} deleted')));
    }
  }

  Future<void> _editCardName(dynamic cardKey, Map card) async {
    final controller = TextEditingController(text: card['name'] as String? ?? '');
    final res = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('Edit Card'),
              content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Name')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
                ElevatedButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text('Save')),
              ],
            ));
    if (res != null && res.isNotEmpty) {
      final newCard = Map<String, dynamic>.from(card);
      newCard['name'] = res;
      await HiveRepo.updateCard(cardKey, newCard);
      await _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Card updated'), backgroundColor: Theme.of(context).colorScheme.secondary));
    }
  }

  Future<void> _renameFolder() async {
    final controller = TextEditingController(text: widget.folderMap['name'] as String? ?? '');
    final res = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('Rename Folder'),
              content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Name')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
                ElevatedButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text('Save')),
              ],
            ));
    if (res != null && res.isNotEmpty) {
      await HiveRepo.updateFolder(widget.folderKey, res);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Folder renamed'), backgroundColor: Theme.of(context).colorScheme.secondary));
      // We can't update widget.folderMap (immutable), so pop back to folders where name will reflect change
      Navigator.pop(context);
    }
  }

  Future<void> _deleteFolder() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: Text('Delete Folder'),
              content: Text('Delete folder "${widget.folderMap['name']}"? Cards will be unassigned.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel')),
                ElevatedButton(onPressed: () => Navigator.pop(context, true), child: Text('Delete')),
              ],
            ));
    if (ok ?? false) {
      await HiveRepo.deleteFolder(widget.folderKey);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final warning = folderCount < 3
        ? Container(
            color: Theme.of(context).brightness == Brightness.light ? Colors.amber.shade50 : Colors.amber.shade900.withOpacity(0.12),
            padding: EdgeInsets.all(8),
            child: Row(children: [
              Icon(Icons.warning, color: Colors.orange),
              SizedBox(width: 8),
              Expanded(child: Text('Warning: You need at least 3 cards in this folder.'))
            ]),
          )
        : SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.folderMap['name'] as String? ?? 'Folder'),
        actions: [
          IconButton(onPressed: _load, icon: Icon(Icons.refresh)),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'rename') await _renameFolder();
              else if (v == 'delete') await _deleteFolder();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete'))
            ],
          )
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: folderCount >= 6 ? null : _showAddCardSheet,
        backgroundColor: folderCount >= 6 ? Colors.grey : Theme.of(context).colorScheme.secondary,
        child: Icon(Icons.add),
        tooltip: folderCount >= 6 ? 'Folder full' : 'Add card',
      ),
      body: Column(
        children: [
          warning,
          Expanded(
            child: loading
                ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
                : (cards.isEmpty
                    ? Center(child: Text('No cards in this folder'))
                    : Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: GridView.builder(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: MediaQuery.of(context).size.width > 600 ? 6 : 3,
                              childAspectRatio: 0.7,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8),
                          itemCount: cards.length,
                          itemBuilder: (context, i) {
                            final e = cards[i];
                            final key = e.key;
                            final c = e.value;
                            return Card(
                              child: Column(
                                children: [
                                  Expanded(
                                      child: Container(
                                          color: Theme.of(context).colorScheme.primaryContainer,
                                          child: Center(child: Text(_suitEmoji(c['suit'] as String), style: TextStyle(fontSize: 36, color: Theme.of(context).colorScheme.primary))))),
                                  Padding(
                                      padding: const EdgeInsets.all(4.0),
                                      child: Text(c['name'] ?? '', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis)),
                                  ButtonBar(
                                    alignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(icon: Icon(Icons.edit, size: 20, color: Theme.of(context).colorScheme.primary), onPressed: () => _editCardName(key, c)),
                                      IconButton(
                                          icon: Icon(Icons.delete_forever, size: 20, color: Colors.redAccent),
                                          onPressed: () => _confirmDelete(key, c)),
                                    ],
                                  )
                                ],
                              ),
                            );
                          },
                        ),
                      )),
          ),
        ],
      ),
    );
  }
}