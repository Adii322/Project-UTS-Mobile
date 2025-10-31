import 'package:get/get.dart';
import 'package:young_care/app/common/controller/user_controller.dart';
import 'package:young_care/app/data/models/pedometer_result.dart';
import 'package:young_care/app/data/models/resource.dart';
import 'package:young_care/app/data/models/daily_step_entry.dart';
import 'package:young_care/app/data/repositories/daily_steps_repository.dart';
import 'package:young_care/app/data/repositories/pedometer_repository.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;


class HomeController extends GetxController {
  HomeController({
    PedometerRepository? pedometerRepository,
    DailyStepsRepository? dailyStepsRepository,
  })  : _pedometerRepository =
            pedometerRepository ?? Get.find<PedometerRepository>(),
        _dailyStepsRepository =
            dailyStepsRepository ?? DailyStepsRepository();

  final UserController userController = Get.find<UserController>();
  final PedometerRepository _pedometerRepository;
  final DailyStepsRepository _dailyStepsRepository;

  final Rx<Resource<PedometerResult>> todayPedometer =
      const Resource<PedometerResult>.initial().obs;
  final Rx<Resource<int>> todaySteps =
      const Resource<int>.initial().obs;

  @override
  void onInit() {
    super.onInit();
    ever(userController.user, (_) {
      fetchTodayPedometer();
      fetchTodaySteps();
    });
  }

  @override
  void onReady() {
    super.onReady();
    fetchTodayPedometer();
    fetchTodaySteps();
  }

  Future<void> refreshAll() async {
    await Future.wait<void>([
      fetchTodayPedometer(),
      fetchTodaySteps(),
    ]);
  }

  // === Tambahan: API Artikel Kesehatan Islami ===
var articles = [].obs;
var isLoadingArticles = false.obs;

// Fungsi ambil artikel islami dari API publik
Future<void> fetchArticles() async {
  isLoadingArticles(true);
  try {
    final url = Uri.parse(
      'https://newsdata.io/api/1/news?apikey=pub_47619c945a8c15f70973d9a8ec1d9&category=health&language=id&q=islam',
    );
    final res = await http.get(url);
    if (res.statusCode == 200) {
      final data = json.decode(res.body);
      articles.value = data['results'] ?? [];
    } else {
      print("Gagal mengambil artikel: ${res.statusCode}");
    }
  } catch (e) {
    print("Error saat fetch artikel: $e");
  } finally {
    isLoadingArticles(false);
  }
}


  Future<void> fetchTodayPedometer() async {
    final String? userId = userController.userId;
    if (userId == null) {
      todayPedometer.value = const Resource<PedometerResult>.empty();
      return;
    }

    todayPedometer.value =
        Resource<PedometerResult>.loading(todayPedometer.value.data);

    try {
      final result =
          await _pedometerRepository.fetchLatestToday(userId: userId);

      if (result == null) {
        todayPedometer.value = const Resource<PedometerResult>.empty();
      } else {
        final computed = _withComputedCalories(result);
        todayPedometer.value = Resource<PedometerResult>.success(computed);
      }
    } catch (error, stackTrace) {
      todayPedometer.value = Resource<PedometerResult>.error(
        'Failed to load pedometer data',
        todayPedometer.value.data,
      );
      Get.log('Failed to fetch pedometer data: $error', isError: true);
      Get.log(stackTrace.toString(), isError: true);
    }
  }

  Future<void> fetchTodaySteps() async {
    final String? userId = userController.userId;
    if (userId == null) {
      todaySteps.value = const Resource<int>.empty();
      return;
    }

    todaySteps.value = Resource<int>.loading(todaySteps.value.data);

    try {
      final DateTime now = DateTime.now();
      final DateTime startOfDay = DateTime(now.year, now.month, now.day);
      final DateTime endOfDay = startOfDay.add(const Duration(days: 1));

      final List<DailyStepEntry> entries =
          await _dailyStepsRepository.fetchEntries(
        userId: userId,
        start: startOfDay,
        end: endOfDay,
        ascending: true,
      );

      final int totalSteps =
          _dailyStepsRepository.calculateCumulativeSteps(entries);

      todaySteps.value = Resource<int>.success(totalSteps);
    } catch (error, stackTrace) {
      todaySteps.value = Resource<int>.error(
        'Failed to load steps',
        todaySteps.value.data,
      );
      Get.log('Failed to fetch daily steps: $error', isError: true);
      Get.log(stackTrace.toString(), isError: true);
    }
  }

  PedometerResult _withComputedCalories(PedometerResult result) {
    final user = userController.user.value;
    if (user == null) return result;
    final calculated = result.calculateBurnCalories(user);
    if (calculated == null) return result;
    return result.copyWith(burnCalories: calculated);
  }
}
