import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/favorite.dart';

typedef OnSelectFavorite = void Function(Favorite f);

class FavoriteList extends StatefulWidget {
  final OnSelectFavorite onSelect;
  const FavoriteList({super.key, required this.onSelect});

  @override
  State<FavoriteList> createState() => _FavoriteListState();
}

class _FavoriteListState extends State<FavoriteList> {
  final _query = TextEditingController();
  List<Favorite> _items = [];
  bool _loading = true;

  Future<void> _load() async {
    setState(() => _loading = true);
    final userId = Supabase.instance.client.auth.currentUser!.id;
    final q = _query.text.trim();
    final supa = Supabase.instance.client;
    final res = await supa
        .from('favorites')
        .select('*')
        .eq('user_id', userId)
        .ilike('name', q.isEmpty ? '%' : '%$q%')
        .order('created_at', ascending: false);
    setState(() {
      _items = (res as List).map((m) => Favorite.fromMap(m)).toList();
      _loading = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _query,
          decoration: InputDecoration(
            labelText: 'Buscar en tu biblioteca',
            suffixIcon: IconButton(
              icon: const Icon(Icons.search),
              onPressed: _load,
            ),
          ),
          onSubmitted: (_) => _load(),
        ),
        const SizedBox(height: 8),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: ListView.separated(
            itemCount: _items.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, i) {
              final f = _items[i];
              return ListTile(
                title: Text(f.name),
                subtitle: Text(
                  '(${f.latitude.toStringAsFixed(4)}, ${f.longitude.toStringAsFixed(4)}) • ${f.isNextDestination ? "Próximo destino" : "Favorito"}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onSelect(f),
              );
            },
          ),
        ),
      ],
    );
  }
}
