import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';

class CategorySubItem {
  const CategorySubItem({
    required this.id,
    required this.name,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String? imageUrl;
}

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.icon,
    required this.homeTileColor,
    required this.gridTileColor,
    this.accentColor = AppColors.accentPurple,
    this.subtitle = '',
    this.subCategories = const [],
    this.imageAsset,
    this.isMoreTile = false,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final IconData icon;
  final Color homeTileColor;
  final Color gridTileColor;
  final Color accentColor;
  final String subtitle;
  final List<CategorySubItem> subCategories;
  final String? imageAsset;
  final bool isMoreTile;
  final int sortOrder;

  static IconData iconForName(String rawName, {String? iconKey}) {
    final key = (iconKey ?? rawName).toLowerCase();
    if (key.contains('car') || key.contains('vehicle') || key.contains('bike')) {
      return Icons.directions_car_outlined;
    }
    if (key.contains('electronic') || key.contains('laptop') || key.contains('phone')) {
      return Icons.laptop_mac_outlined;
    }
    if (key.contains('camera') || key.contains('photo') || key.contains('drone')) {
      return Icons.camera_alt_outlined;
    }
    if (key.contains('gam') || key.contains('console') || key.contains('ps5') || key.contains('xbox')) {
      return Icons.sports_esports_outlined;
    }
    if (key.contains('outdoor') || key.contains('trek') || key.contains('camp')) {
      return Icons.terrain_outlined;
    }
    if (key.contains('entertain') || key.contains('audio') || key.contains('speaker') || key.contains('projector')) {
      return Icons.speaker_outlined;
    }
    if (key.contains('fashion') || key.contains('bag') || key.contains('watch')) {
      return Icons.shopping_bag_outlined;
    }
    if (key.contains('tool')) {
      return Icons.handyman_outlined;
    }
    if (key.contains('furniture') || key.contains('chair')) {
      return Icons.chair_outlined;
    }
    return Icons.category_outlined;
  }

  factory CategoryItem.fromFirestore(
    String id,
    Map<String, dynamic> map, {
    int index = 0,
  }) {
    final name = map['name']?.toString() ?? 'Category';
    final rawUrl = map['imageUrl']?.toString().trim() ?? '';
    final validImage =
        rawUrl.startsWith('http://') || rawUrl.startsWith('https://')
            ? rawUrl
            : null;
    final accent = AppColors.fromHex(
      map['accentColor']?.toString(),
      AppColors.categoryAccentAt(index, name: name),
    );
    final softTint = AppColors.tintForAccent(accent, strength: 0.14);

    final rawSubs = map['subCategories'];
    final subs = <CategorySubItem>[];
    if (rawSubs is List) {
      for (final item in rawSubs) {
        if (item is Map) {
          final subName = item['name']?.toString().trim() ?? '';
          if (subName.isEmpty) continue;
          final subUrl = item['imageUrl']?.toString().trim();
          subs.add(
            CategorySubItem(
              id: item['id']?.toString() ?? subName,
              name: subName,
              imageUrl: (subUrl != null &&
                      (subUrl.startsWith('http://') ||
                          subUrl.startsWith('https://')))
                  ? subUrl
                  : null,
            ),
          );
        }
      }
    }

    return CategoryItem(
      id: id,
      name: name,
      icon: iconForName(name, iconKey: map['iconKey']?.toString()),
      homeTileColor: softTint,
      gridTileColor: softTint,
      accentColor: accent,
      subtitle: map['subtitle']?.toString() ??
          map['description']?.toString() ??
          'Explore curated $name rentals',
      subCategories: subs,
      imageAsset: validImage,
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? index,
    );
  }
}
