import 'dart:async';
import 'dart:math';

import 'package:collection/algorithms.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:sprintf/sprintf.dart';
import 'package:tensioncare_web_viewer/api_client.dart';
import 'package:tensioncare_web_viewer/chart_helper.dart';
import 'package:tensioncare_web_viewer/consts.dart';
import 'package:tensioncare_web_viewer/graph_color_info_widget.dart';
import 'package:tensioncare_web_viewer/measure_size.dart';
import 'package:tensioncare_web_viewer/recording_model.dart';
import 'package:video_player/video_player.dart';
import 'dart:html' as html;
import 'package:http/http.dart' as http;

class ReplayPage extends StatefulWidget {
  final String videoId;

  const ReplayPage({super.key, required this.videoId});

  @override
  State<StatefulWidget> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  var loading = false;
  Recording? recording;

  var maxValue = 0.0;
  var _start = 0.0;
  var _end = 0.0;

  List<MeasurePoint>? leftPoints;
  List<MeasurePoint>? rightPoints;

  var _scaleStart = 0.0;
  var _scaleEnd = 0.0;

  final _chartKey = GlobalKey();

  VideoPlayerController? _videoController;
  Timer? _timer;

  var _replayOffset = 0;

  var priorPlaying = false;

  var bottomSize = 0.0;
  var topSize = 0.0;

  var _showReplayChart = false;
  var _showVideoForceLive = true;
  var _checkingExists = false;

  var _videoExists = false;

  @override
  void initState() {
    _loadData();
    super.initState();
  }

  void _loadData() async {
    setState(() {
      loading = true;
    });

    var existsFuture = checkIfVideoExists(widget.videoId);

    try {
      var data = await ApiClient.apiGet(
        baseUrl: 'pac-tensioncare-storage.s3.eu-central-1.amazonaws.com',
        urlExtension: '/${widget.videoId}/data.tcrp',
        rawBytes: true,
      );
      recording = Recording.readRecordingFromBuffer(data);

      leftPoints = [];
      rightPoints = [];

      _start = recording!.replay.first.timestamp.toDouble();
      _end = recording!.replay.last.timestamp.toDouble();

      for (var entry in recording!.replay) {
        // logd(entry);
        if (entry.value > maxValue) {
          maxValue = entry.value;
        }

        var point = MeasurePoint(entry.timestamp.toDouble(), entry.value);

        switch (entry.position) {
          case SensorPosition.left:
            leftPoints?.add(point);
            break;
          case SensorPosition.right:
            rightPoints?.add(point);
            break;
        }
      }

      _videoExists = await existsFuture;

      if (recording!.hasVideo && _videoExists) {
        setState(() {
          _videoController = VideoPlayerController.networkUrl(
            Uri.parse('https://pac-tensioncare-storage.s3.eu-central-1.amazonaws.com/${widget.videoId}/video_raw.mp4'),
          );

          _videoController?.initialize().then((value) {
            if (mounted) {
              setState(() {});
            }
          });
          _videoController?.addListener(() {
            if (_videoController?.value.isPlaying == false && _timer != null) {
              setState(() {
                _stopTimer();
              });
            }
            if (_videoController?.value.isPlaying == true && _timer == null) {
              setState(() {
                _startTimer();
              });
            }
          });
        });
      }
    } catch (ex, stack) {
      logd('Error loading data $ex');
    }

    setState(() {
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: SafeArea(child: loading ? _buildLoading() : _buildReplay()));
  }

  Widget _buildLoading() {
    return Center(child: CircularProgressIndicator());
  }

  Widget _buildReplay() {
    var recording = this.recording;

    if (recording == null) {
      return Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text("Die Aufzeichnung konnte nicht geladen werden", style: TextStyle(fontSize: 28))),
      );
    }

    return _videoController != null && !_showReplayChart ? _buildVideoBody(recording) : _buildChartBody(recording);
  }

  Widget _buildVideoBody(Recording recording) {
    var controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return Center(child: Text("Lade Video"));
    }

    var timestamp = recording.startTimestamp + _replayOffset;

    return Container(
      color: Colors.black,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Stack(
            children: [
              _buildPlayer(controller),
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: MeasureSize(
                  onChange: (size) {
                    setState(() {
                      topSize = size.height;
                    });
                  },
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(100)),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                        child: Text(
                          sprintf('%02d:%02d', [_replayOffset ~/ 60000, (_replayOffset ~/ 1000) % 60]),
                          style: TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: topSize,
                bottom: bottomSize,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    if (controller.value.isPlaying) {
                      setState(() {
                        controller.pause();
                      });
                    } else {
                      setState(() {
                        controller.play();
                      });
                    }
                  },
                  child: Center(
                    child: controller.value.isPlaying || priorPlaying
                        ? const SizedBox.shrink()
                        : Container(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(1000)),
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 64),
                          ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: MeasureSize(
                  onChange: (size) {
                    setState(() {
                      bottomSize = size.height;
                    });
                  },
                  child: Container(
                    color: Colors.black54,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: _buildBottomVideoData(controller, timestamp),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: Row(
                  children: [
                    _buildDownloadButton(),
                    SizedBox(width: 16),
                    _buildToggleForceButton(),
                    SizedBox(width: 16),
                    _buildToggleChartButton(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Container _buildToggleChartButton() {
    return Container(
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(100)),
      child: InkWell(
        onTap: () {
          setState(() {
            _showReplayChart = !_showReplayChart;
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Icon(_showReplayChart ? Icons.play_arrow : Icons.show_chart, color: Colors.white),
        ),
      ),
    );
  }

  Container _buildDownloadButton() {
    return Container(
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(100)),
      child: InkWell(
        onTap: _pressedDownloadButton,
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Icon(Icons.download, color: Colors.white),
        ),
      ),
    );
  }

  void _pressedDownloadButton() async {
    if (_checkingExists) {
      return;
    }

    _checkingExists = true;
    try {
      var exists = await checkIfFileExists(widget.videoId);
      _checkingExists = false;

      if (!mounted) {
        return;
      }

      print(exists);
      if (!exists) {
        showDialog(
          context: context,
          barrierDismissible: true,
          builder: (BuildContext context) {
            return AlertDialog(
              title: const Text(
                "Hinweis",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: const Text(
                "Dieses Video steht derzeit noch nicht zum Download bereit.\n"
                    "Bitte versuche es später erneut.",
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text("OK"),
                ),
              ],
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.0),
              ),
            );
          },
        );
        return;
      }
    } catch (ex, stack) {
      _checkingExists = false;
    }


    var url = 'https://pac-tensioncare-storage.s3.eu-central-1.amazonaws.com/${widget.videoId}/video_overlay.mp4';

    // Holt direkt einen Blob (ResponseType 'blob' ist wichtig)
    final req = await html.HttpRequest.request(
      url,
      method: 'GET',
      responseType: 'blob',
      requestHeaders: {
        // nur wenn nötig; meist leer lassen
        // 'Accept': 'video/mp4',
      },
    );

    final blob = req.response as html.Blob;
    final objectUrl = html.Url.createObjectUrlFromBlob(blob);

    var date = DateFormat(
      "dd.MM.yyyy HH:mm",
    ).format(DateTime.fromMillisecondsSinceEpoch(recording?.startTimestamp ?? 0).toLocal());

    final a = html.AnchorElement(href: objectUrl)..download = 'TensionCARE $date ${recording?.description}.mp4';
    a.click();

    html.Url.revokeObjectUrl(objectUrl);
  }

  Container _buildToggleForceButton() {
    return Container(
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(100)),
      child: InkWell(
        onTap: () {
          setState(() {
            _showVideoForceLive = !_showVideoForceLive;
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(SensorPosition.left.asset, color: Colors.white, width: 24, height: 24),
        ),
      ),
    );
  }

  Column _buildBottomVideoData(VideoPlayerController controller, int timestamp, [bool includeSlider = true]) {
    MeasurePoint? left;
    MeasurePoint? right;

    var leftReplay = <MeasurePoint>[];
    var leftPoints = this.leftPoints;
    if (leftPoints != null && leftPoints.isNotEmpty) {
      var index = lowerBound(
        leftPoints,
        MeasurePoint(timestamp.toDouble(), 0),
        compare: (p0, p1) => p0.timestamp.compareTo(p1.timestamp),
      );

      for (var i = max(0, index - (10 * 15)); i < leftPoints.length && i <= index; i++) {
        leftReplay.add(leftPoints[i]);
      }

      if (index >= 0 && index < leftPoints.length) {
        left = leftPoints[index];

        if (timestamp - left.timestamp > 5000) {
          left = null;
        }
      }
    }

    var rightReplay = <MeasurePoint>[];
    var rightPoints = this.rightPoints;
    if (rightPoints != null && rightPoints.isNotEmpty) {
      var index = lowerBound(
        rightPoints,
        MeasurePoint(timestamp.toDouble(), 0),
        compare: (p0, p1) => p0.timestamp.compareTo(p1.timestamp),
      );

      for (var i = max(0, index - (10 * 15)); i < rightPoints.length && i <= index; i++) {
        rightReplay.add(rightPoints[i]);
      }

      if (index >= 0 && index < rightPoints.length) {
        right = rightPoints[index];

        if (timestamp - right.timestamp > 5000) {
          right = null;
        }
      }
    }

    rightReplay.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    leftReplay.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (includeSlider)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.grey,
              thumbShape: SliderComponentShape.noOverlay,
              thumbColor: Colors.transparent,
            ),
            child: Slider(
              value: controller.value.position.inMilliseconds.toDouble(),
              min: 0,
              max: controller.value.duration.inMilliseconds.toDouble(),
              overlayColor: WidgetStateProperty.all(Colors.transparent),
              onChangeStart: (value) {
                priorPlaying = controller.value.isPlaying;
                controller.pause();
              },
              onChangeEnd: (value) {
                if (priorPlaying) {
                  controller.play();
                }
              },
              onChanged: (value) {
                if (_replayOffset ~/ 1000 == value.round() ~/ 1000) {
                  return;
                }
                setState(() {
                  _replayOffset = value.round();
                  controller.seekTo(Duration(milliseconds: value.round()));
                });
              },
            ),
          ),
        if (_showVideoForceLive) _buildGraph(timestamp, leftReplay, rightReplay),
        Row(
          mainAxisSize: MainAxisSize.max,
          children: [
            Expanded(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showVideoForceLive)
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(100), color: leftGraphColor),
                      ),
                    if (_showVideoForceLive) const SizedBox(width: 8),
                    SensorForceWidget(
                      rawForce: left?.value,
                      position: SensorPosition.left,
                      duration: 66,
                      usedInReplay: true,
                      showCircle: !_showVideoForceLive,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showVideoForceLive)
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(100), color: rightGraphColor),
                      ),
                    if (_showVideoForceLive) const SizedBox(width: 8),
                    SensorForceWidget(
                      rawForce: right?.value,
                      position: SensorPosition.right,
                      duration: 66,
                      usedInReplay: true,
                      showCircle: !_showVideoForceLive,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<bool> checkIfFileExists(String videoId) async {
    final url = 'https://pac-tensioncare-storage.s3.eu-central-1.amazonaws.com/$videoId/video_overlay.mp4';
    final response = await http.head(Uri.parse(url));

    if (response.statusCode == 200) {
      return true;
    }

    return false;
  }

  Future<bool> checkIfVideoExists(String videoId) async {
    final url = 'https://pac-tensioncare-storage.s3.eu-central-1.amazonaws.com/$videoId/video_raw.mp4';
    final response = await http.head(Uri.parse(url));

    if (response.statusCode == 200) {
      return true;
    }

    return false;
  }

  Widget _buildGraph(int currentTimestamp, List<MeasurePoint> leftData, List<MeasurePoint> rightData) {
    var min = currentTimestamp.toDouble() - 5000;
    var maxLeft = 0.0;
    for (var point in leftData) {
      if (point.timestamp >= min && point.timestamp <= currentTimestamp && point.value > maxLeft) {
        maxLeft = point.value;
      }
    }

    var maxRight = 0.0;
    for (var point in rightData) {
      if (point.timestamp >= min && point.timestamp <= currentTimestamp && point.value > maxRight) {
        maxRight = point.value;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.max,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sprintf("%.2f kg", [maxLeft]),
                  style: const TextStyle(color: leftGraphColor, fontWeight: fontWeightMedium),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  sprintf("%.2f kg", [maxRight]),
                  style: const TextStyle(color: rightGraphColor, fontWeight: fontWeightMedium),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Container(
          width: double.infinity,
          height: 75,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: LineChart(
            LineChartData(
              backgroundColor: Colors.transparent,
              rangeAnnotations: RangeAnnotations(
                horizontalRangeAnnotations: ChartHelper.buildHorizontalRangeAnnotations(maxValue),
              ),
              minY: 0,
              minX: min,
              maxX: currentTimestamp.toDouble(),
              clipData: const FlClipData.all(),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawHorizontalLine: true,
                drawVerticalLine: true,
                horizontalInterval: 1,
                verticalInterval: 1000,
                getDrawingHorizontalLine: (value) {
                  return const FlLine(color: Colors.blueGrey, strokeWidth: 0.4, dashArray: [8, 0]);
                },
                getDrawingVerticalLine: (value) {
                  return const FlLine(color: Colors.blueGrey, strokeWidth: 0.4, dashArray: [8, 0]);
                },
              ),
              titlesData: const FlTitlesData(
                show: false,
                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              lineBarsData: [
                LineChartBarData(spots: leftData, color: leftGraphColor, dotData: FlDotData(show: false)),
                LineChartBarData(spots: rightData, color: rightGraphColor, dotData: FlDotData(show: false)),
              ],
              lineTouchData: const LineTouchData(enabled: false),
            ),
            duration: Duration.zero,
          ),
        ),
      ],
    );
  }

  Widget _buildPlayer(VideoPlayerController controller) {
    return AspectRatio(aspectRatio: controller.value.aspectRatio, child: VideoPlayer(controller));
  }

  Widget _buildChartBody(Recording recording) {
    return Column(
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Padding(padding: EdgeInsets.fromLTRB(44, 8, 0, 4), child: Text('[kg]')),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 22),
            child: Stack(
              children: [
                Listener(
                  onPointerSignal: (pointerSignal) {
                    if (pointerSignal is PointerScrollEvent) {
                      double delta = pointerSignal.scrollDelta.dy;

                      // RenderBox holen
                      RenderBox? box = _chartKey.currentContext?.findRenderObject() as RenderBox?;
                      if (box == null) return;

                      // Mausposition relativ zum Chart (local)
                      Offset chartOffset = box.globalToLocal(pointerSignal.position);

                      // Chartbreite (ohne Achsentitel)
                      double width = box.size.width - 44;
                      // focalPoint berechnen (ohne Achsentitel-Offset)
                      double focalPoint = chartOffset.dx - 44;
                      // Clamp, falls außerhalb
                      focalPoint = focalPoint.clamp(0, width);

                      double focalPercentage = focalPoint / width;

                      double zoomFactor = 1 - delta * 0.001;
                      double scalePercentage = 1 - zoomFactor;
                      scalePercentage = max(-0.99, min(2, scalePercentage));

                      setState(() {
                        double range = _end - _start;
                        var left = range * focalPercentage;
                        var right = range * (1 - focalPercentage);
                        _start = _start - (left * scalePercentage);
                        _end = _end + (right * scalePercentage);
                      });
                    }
                  },
                  child: GestureDetector(
                    dragStartBehavior: DragStartBehavior.down,
                    onScaleStart: (details) {
                      _scaleStart = _start;
                      _scaleEnd = _end;
                    },
                    onScaleUpdate: (details) {
                      var width = _chartKey.currentContext?.size?.width;
                      if (width == null) {
                        logd('no width');
                        return;
                      }

                      //Left space for titles
                      width -= 44;

                      var focalPoint = details.localFocalPoint.dx;

                      //Left space for titles
                      focalPoint -= 44;

                      var focalPercentage = focalPoint / width;

                      double scale;
                      if (details.scale < 1) {
                        scale = details.scale * details.scale * details.scale;
                      } else {
                        scale = sqrt(details.scale);
                      }

                      var scalePercentage = 1 - scale;

                      scalePercentage = max(-0.99, min(2, scalePercentage));

                      var percentage = details.focalPointDelta.dx / width;
                      var panRange = _end - _start;
                      var scaleRange = _scaleEnd - _scaleStart;

                      setState(() {
                        _start -= panRange * percentage;
                        _end -= panRange * percentage;

                        _scaleStart -= scaleRange * percentage;
                        _scaleEnd -= scaleRange * percentage;

                        var range = _scaleEnd - _scaleStart;

                        var left = range * focalPercentage;
                        var right = range * (1 - focalPercentage);

                        _start = _scaleStart - (left * scalePercentage);
                        _end = _scaleEnd + (right * scalePercentage);
                      });
                    },
                    child: AbsorbPointer(
                      absorbing: true,
                      child: LayoutBuilder(
                        builder: (context, constraints) => _buildChart(recording, constraints.maxWidth),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Row(
                    children: [
                      GraphColorInfoWidget(),
                      if (_videoController != null) SizedBox(width: 12),
                      if (_videoController != null) _buildToggleChartButton(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Align(
          alignment: Alignment.centerRight,
          child: Padding(padding: EdgeInsets.only(right: 22), child: Text('[mm:ss]')),
        ),
      ],
    );
  }

  Widget _buildChart(Recording recording, double width) {
    var leftData = leftPoints;
    var rightData = rightPoints;

    var max = 0.0;
    for (var point in leftData ?? []) {
      if (point.x >= _start && point.x <= _end && point.y > max) {
        max = point.y;
      }
    }

    for (var point in rightData ?? []) {
      if (point.x >= _start && point.x <= _end && point.y > max) {
        max = point.y;
      }
    }

    return LineChart(
      LineChartData(
        backgroundColor: Colors.transparent,
        rangeAnnotations: RangeAnnotations(
          horizontalRangeAnnotations: ChartHelper.buildHorizontalRangeAnnotations(max),
        ),
        minY: 0,
        maxY: max,
        minX: _start,
        maxX: _end,
        clipData: const FlClipData.all(),
        gridData: const FlGridData(show: true, drawHorizontalLine: true, drawVerticalLine: true),
        titlesData: ChartHelper.buildTitlesData(_start, _end, width, recording.startTimestamp, true),
        lineBarsData: [
          if (leftData != null && leftData.isNotEmpty)
            LineChartBarData(spots: leftData, color: leftGraphColor, dotData: const FlDotData(show: false)),
          if (rightData != null && rightData.isNotEmpty)
            LineChartBarData(spots: rightData, color: rightGraphColor, dotData: const FlDotData(show: false)),
        ],
      ),
      key: _chartKey,
      duration: Duration.zero,
    );
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = null;
    var controller = _videoController;
    if (controller == null) {
      return;
    }

    _timer = Timer.periodic(const Duration(milliseconds: 1000 ~/ 60), (timer) async {
      var value = await controller.position;
      if (value != null) {
        setState(() {
          _replayOffset = value.inMilliseconds;
        });
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }
}

class MeasurePoint extends FlSpot {
  final double timestamp;
  final double value;

  const MeasurePoint(this.timestamp, this.value) : super(timestamp, value);
}

class SensorForceWidget extends StatelessWidget {
  final double? rawForce;
  final int duration;
  final SensorPosition position;
  final bool usedInReplay;
  final bool showCircle;

  const SensorForceWidget({
    super.key,
    required this.rawForce,
    required this.position,
    this.duration = 250,
    this.usedInReplay = false,
    this.showCircle = true,
  });

  @override
  Widget build(BuildContext context) {
    var force = rawForce ?? 0;
    var displayValue = min(force, defaultAlarmThreshold);
    var percentage = max(0, displayValue / defaultAlarmThreshold);

    Color percentageColor;
    Color textColor;

    if (force >= defaultAlarmThreshold) {
      percentageColor = graphRedColor;
      textColor = graphRedColor;
    } else if (force >= defaultWarningThreshold) {
      percentageColor = graphOrangeColor;
      textColor = graphOrangeColor;
    } else if (force < defaultRelieveThreshold) {
      percentageColor = graphOrangeColor;
      textColor = graphOrangeColor;
    } else {
      percentageColor = graphGreenColor;
      if (usedInReplay) {
        textColor = graphGreenColor;
      } else {
        textColor = greenColor;
      }
    }

    if (rawForce == null) {
      percentageColor = Colors.grey;
      textColor = Colors.grey;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (showCircle)
          SizedBox(
            width: 100,
            height: 100,
            child: CircularPercentIndicator(
              percent: percentage.toDouble(),
              radius: 50,
              animation: true,
              animationDuration: duration,
              animateFromLastPercent: true,
              lineWidth: 10,
              progressColor: percentageColor,
              center: Padding(
                padding: const EdgeInsets.all(15.0),
                child: Image.asset(position.asset, gaplessPlayback: true, color: textColor),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Opacity(
          opacity: rawForce == null ? 0 : 1,
          child: Text(
            sprintf("%.2f kg", [force]),
            style: TextStyle(
              fontSize: 26,
              fontWeight: fontWeightMedium,
              color: textColor,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
