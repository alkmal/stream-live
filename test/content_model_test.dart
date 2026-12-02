import 'package:flutter_test/flutter_test.dart';
import 'package:iptv/model/category_model.dart';
import 'package:iptv/model/edu_lesson_model.dart';
import 'package:iptv/model/stream_series_model.dart';

void main() {
  test('series category ids normalize numeric API values to strings', () {
    final series = StreamSeriesModel.fromJson({
      'series_id': 10,
      'name': 'Series',
      'category_id': 1243,
    });

    expect(series.categoryId, '1243');
  });

  test('category ids and parent ids accept numeric JSON values', () {
    final category = CategoryModel.fromJson({
      'category_id': 1243,
      'category_name': 'مسلسلات رمضان 2026',
      'parent_id': '12',
    });

    expect(category.categoryId, '1243');
    expect(category.parentId, 12);
  });

  test('YouTube links support embed and Shorts URLs', () {
    final embed = EduLesson.fromJson({
      'id': 1,
      'name': 'Embed',
      'lesson_link_type': 'YT',
      'lesson_link': 'https://www.youtube.com/embed/abc123',
    });
    final shorts = EduLesson.fromJson({
      'id': 2,
      'name': 'Shorts',
      'lesson_link': 'https://youtube.com/shorts/xyz789',
    });

    expect(embed.youtubeId, 'abc123');
    expect(shorts.youtubeId, 'xyz789');
    expect(shorts.isYoutube, isTrue);
    expect(
      embed.youtubeUrl,
      'https://www.youtube.com/watch?v=abc123',
    );
  });
}
