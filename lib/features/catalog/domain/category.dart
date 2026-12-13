import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.icon,
    required this.homeTileColor,
    required this.gridTileColor,
    this.imageAsset,
    this.isMoreTile = false,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final IconData icon;
  final Color homeTileColor;
  final Color gridTileColor;
  final String? imageAsset;
  final bool isMoreTile;
  final int sortOrder;

  static IconData iconForName(String rawName, {String? iconKey}) {
    final key = (iconKey ?? rawName).toLowerCase();
    if (key.contains('car') || key.contains('vehicle')) {
      return Icons.directions_car_outlined;
    }
    if (key.contains('electronic') || key.contains('laptop') || key.contains('phone')) {
      return Icons.laptop_mac_outlined;
    }
    if (key.contains('camera') || key.contains('photo') || key.contains('drone')) {
      return Icons.camera_alt_outlined;
    }
    if (key.contains('gam') || key.contains('console')) {
      return Icons.sports_esports_outlined;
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
    final mintFirst = index.isEven;

    return CategoryItem(
      id: id,
      name: name,
      icon: iconForName(name, iconKey: map['iconKey']?.toString()),
      homeTileColor: mintFirst ? AppColors.mintSoft : AppColors.lavenderPayable,
      gridTileColor: mintFirst ? AppColors.mintSoft : AppColors.lavenderPayable,
      imageAsset: validImage,
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? index,
    );
  }
}
