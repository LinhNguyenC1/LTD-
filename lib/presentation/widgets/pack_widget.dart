import 'dart:io' show File;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../data/models/food.dart';

class PackWidget extends StatelessWidget {
  const PackWidget({super.key, required this.food, this.small = false});
  final Food food;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final Color packBgColor = switch (food.tone) {
      'brown' => const Color(0xFF6E4D3B),
      'green' => const Color(0xFF4D6E42),
      'gold' => const Color(0xFFB08638),
      _ => const Color(0xFF7B8B94),
    };

    final double width = small ? 54 : 120;
    final double height = small ? 64 : 155;
    final double radius = small ? 8 : 10;
    final rawImage = food.imageUrl?.trim();

    if (rawImage != null && rawImage.isNotEmpty) {
      // Tier 1: Network URL (Open Food Facts)
      if (rawImage.startsWith('http://') || rawImage.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: width,
            height: height,
            child: Image.network(
              rawImage,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return _buildLoadingPlaceholder(packBgColor, width, height, radius);
              },
              errorBuilder: (_, __, ___) => _buildFallbackPack(packBgColor),
            ),
          ),
        );
      }

      // Tier 2: Local file path (OCR / local camera capture)
      if (!kIsWeb) {
        final localFile = _resolveLocalFile(rawImage);
        if (localFile != null && localFile.existsSync()) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: SizedBox(
              width: width,
              height: height,
              child: Image.file(
                localFile,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallbackPack(packBgColor),
              ),
            ),
          );
        }
      }
    }

    // Tier 3: Fallback illustrated pack
    return _buildFallbackPack(packBgColor);
  }

  File? _resolveLocalFile(String rawPath) {
    try {
      final path = rawPath.startsWith('file://')
          ? Uri.parse(rawPath).toFilePath()
          : rawPath;
      if (path.trim().isEmpty) return null;
      return File(path);
    } catch (_) {
      return null;
    }
  }

  Widget _buildLoadingPlaceholder(
    Color packBgColor,
    double width,
    double height,
    double radius,
  ) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: packBgColor.withAlpha(38),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: Icon(
          Icons.eco_outlined,
          size: small ? 18 : 30,
          color: packBgColor,
        ),
      ),
    );
  }

  Widget _buildFallbackPack(Color packBgColor) {
    return Container(
      width: small ? 54 : 120,
      height: small ? 64 : 155,
      padding: EdgeInsets.all(small ? 3 : 8),
      decoration: BoxDecoration(
        color: packBgColor,
        borderRadius: BorderRadius.circular(small ? 8 : 10),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: small ? 48 : 104,
          height: small ? 58 : 139,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                food.brand,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: small ? 8 : 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                    vertical: small ? 2 : 6, horizontal: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8EA),
                  borderRadius: BorderRadius.circular(small ? 4 : 6),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.eco,
                      size: small ? 10 : 22,
                      color: packBgColor,
                    ),
                    Text(
                      food.name
                          .replaceAll('Bánh ', '')
                          .replaceAll('Thanh ', ''),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: packBgColor,
                        fontSize: small ? 7 : 10,
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                food.weight,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withAlpha(230),
                  fontSize: small ? 7 : 9,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
