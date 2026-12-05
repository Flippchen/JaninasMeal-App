import 'package:flutter/material.dart';

import '../data/meal_store.dart';
import '../models/meal.dart';

/// Shows a recipe's picture: from the internet, from the device or the
/// default placeholder.
class MealImage extends StatelessWidget {
  const MealImage({super.key, required this.meal, this.fit = BoxFit.cover});

  final Meal meal;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final store = MealStoreScope.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      final cacheWidth = (width * dpr).round().clamp(64, 2048);
      Widget placeholder(BuildContext _, Object _, StackTrace? _) =>
          MealImagePlaceholder(cacheWidth: cacheWidth, fit: fit);

      if (meal.hasNetworkImage) {
        return Image.network(
          meal.imageUrl!.trim(),
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: cacheWidth,
          errorBuilder: placeholder,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
        );
      }
      return Image.file(
        store.storage.imageFile(meal.id),
        key: ValueKey('${meal.id}#${store.imageVersion(meal.id)}'),
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: cacheWidth,
        errorBuilder: placeholder,
      );
    });
  }
}

class MealImagePlaceholder extends StatelessWidget {
  const MealImagePlaceholder({super.key, this.cacheWidth, this.fit = BoxFit.cover});
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/stockimage.png',
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: cacheWidth,
    );
  }
}
