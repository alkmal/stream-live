// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:convert';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

class WebHlsPlayer extends StatefulWidget {
  final String url;
  final String title;
  final bool? isLive;
  final bool showMuteFullscreenControls;

  const WebHlsPlayer({
    super.key,
    required this.url,
    required this.title,
    this.isLive,
    this.showMuteFullscreenControls = true,
  });

  @override
  State<WebHlsPlayer> createState() => _WebHlsPlayerState();
}

class _WebHlsPlayerState extends State<WebHlsPlayer> {
  late final String _viewType;
  late final String _elementId;
  html.VideoElement? _video;
  int _sourceVersion = 0;

  bool get _isLiveMedia {
    if (widget.isLive != null) return widget.isLive!;
    final path = Uri.tryParse(widget.url)?.path.toLowerCase() ??
        widget.url.toLowerCase().split('?').first;
    return path.endsWith('.ts') || path.endsWith('.m3u8');
  }

  @override
  void initState() {
    super.initState();
    _elementId = 'streamlive-video-${DateTime.now().microsecondsSinceEpoch}';
    _viewType = 'streamlive-hls-view-$_elementId';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final wrapper = html.DivElement()
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#000'
        ..style.position = 'relative'
        ..style.overflow = 'hidden';

      final video = html.VideoElement()
        ..id = _elementId
        ..controls = !_isLiveMedia
        ..autoplay = _isLiveMedia
        ..muted = false
        ..volume = 1
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'contain'
        ..style.backgroundColor = '#000';
      video.setAttribute('playsinline', 'true');
      video.setAttribute('webkit-playsinline', 'true');
      wrapper.children.add(video);

      if (_isLiveMedia) {
        final liveBadge = html.DivElement()
          ..text = '● مباشر'
          ..style.position = 'absolute'
          ..style.left = '12px'
          ..style.bottom = '12px'
          ..style.padding = '6px 11px'
          ..style.borderRadius = '999px'
          ..style.backgroundColor = 'rgba(194, 35, 35, .94)'
          ..style.color = '#fff'
          ..style.fontFamily = 'Almarai, Arial, sans-serif'
          ..style.fontSize = '13px'
          ..style.fontWeight = '700'
          ..style.zIndex = '5'
          ..style.pointerEvents = 'none';
        wrapper.children.add(liveBadge);
      }

      final playerActions = html.DivElement()
        ..style.position = 'absolute'
        ..style.left = _isLiveMedia ? 'auto' : '12px'
        ..style.right = _isLiveMedia ? '12px' : 'auto'
        ..style.top = _isLiveMedia ? 'auto' : '72px'
        ..style.bottom = _isLiveMedia ? '12px' : 'auto'
        ..style.display = 'flex'
        ..style.gap = '8px'
        ..style.zIndex = '6';
      final soundButton = html.ButtonElement()
        ..text = '🔊'
        ..title = 'كتم الصوت'
        ..setAttribute('aria-label', 'كتم الصوت')
        ..style.border = '1px solid rgba(255,255,255,.22)'
        ..style.borderRadius = '50%'
        ..style.width = '42px'
        ..style.height = '42px'
        ..style.padding = '0'
        ..style.backgroundColor = 'rgba(12, 16, 24, .78)'
        ..style.color = '#fff'
        ..style.fontSize = '17px'
        ..style.cursor = 'pointer';
      soundButton.onClick.listen((event) {
        event.stopPropagation();
        video.muted = !video.muted;
        soundButton.text = video.muted ? '🔇' : '🔊';
        soundButton.title = video.muted ? 'إلغاء كتم الصوت' : 'كتم الصوت';
        soundButton.setAttribute(
          'aria-label',
          video.muted ? 'إلغاء كتم الصوت' : 'كتم الصوت',
        );
        if (!video.muted) {
          video.play().catchError((_) {});
        }
      });
      final fullscreenButton = html.ButtonElement()
        ..text = '⛶'
        ..title = 'ملء الشاشة'
        ..setAttribute('aria-label', 'ملء الشاشة')
        ..style.border = '1px solid rgba(255,255,255,.22)'
        ..style.borderRadius = '50%'
        ..style.width = '42px'
        ..style.height = '42px'
        ..style.padding = '0'
        ..style.backgroundColor = 'rgba(12, 16, 24, .78)'
        ..style.color = '#fff'
        ..style.fontSize = '22px'
        ..style.cursor = 'pointer';
      fullscreenButton.onClick.listen((event) {
        event.stopPropagation();
        if (html.document.fullscreenElement != null) {
          html.document.exitFullscreen();
        } else {
          // Fullscreen the document so Flutter overlays (back/title/episodes)
          // remain visible above the video.
          html.document.documentElement?.requestFullscreen();
        }
      });
      if (widget.showMuteFullscreenControls) {
        playerActions.children.addAll([soundButton, fullscreenButton]);
        wrapper.children.add(playerActions);
      }

      final message = html.DivElement()
        ..id = '$_elementId-message'
        ..style.position = 'absolute'
        ..style.top = '0'
        ..style.right = '0'
        ..style.bottom = '0'
        ..style.left = '0'
        ..style.display = 'none'
        ..style.alignItems = 'center'
        ..style.justifyContent = 'center'
        ..style.textAlign = 'center'
        ..style.direction = 'rtl'
        ..style.padding = '24px'
        ..style.background = 'rgba(0, 0, 0, 0.75)'
        ..style.color = '#fff'
        ..style.fontFamily = 'Almarai, Arial, sans-serif'
        ..style.fontSize = '16px'
        ..style.lineHeight = '1.8'
        ..style.zIndex = '10';
      wrapper.children.add(message);

      _attachPlayer(video);
      return wrapper;
    });
  }

  void _attachPlayer(html.VideoElement video) {
    _cleanup();
    _video = video;
    final version = (++_sourceVersion).toString();
    video.dataset['streamliveVersion'] = version;
    final urlJson = jsonEncode(widget.url);
    final sourcePathJson =
        jsonEncode(Uri.tryParse(widget.url)?.path.toLowerCase() ?? '');
    final elementIdJson = jsonEncode(_elementId);
    final isLiveJson = jsonEncode(_isLiveMedia);

    void runAttachScript() {
      final script = html.ScriptElement()
        ..type = 'text/javascript'
        ..text = '''
(function() {
  var targetId = $elementIdJson;
  var source = $urlJson;
  var isLiveContent = $isLiveJson;
  var messageId = targetId + '-message';
  var waitingTimer = null;
  var recoveryTimer = null;
  var recoveryAttempts = 0;
  var generation = 0;
  var attachedVideo = null;
  var sourcePath = $sourcePathJson;
  var isTs = sourcePath.endsWith('.ts');
  var isHls = sourcePath.endsWith('.m3u8');

  function setMessage(text, canRetry) {
    var box = document.getElementById(messageId);
    if (!box) return;
    if (!text) {
      box.style.display = 'none';
      box.innerHTML = '';
      box.style.background = 'transparent';
      box.style.pointerEvents = 'none';
      return;
    }
    box.style.display = 'flex';
    box.style.background = 'rgba(0, 0, 0, 0.75)';
    box.style.pointerEvents = 'auto';
    box.innerHTML =
      '<div>' +
      '<div style="font-weight:700;font-size:18px;margin-bottom:8px;">' + text + '</div>' +
      '<div style="opacity:.82;margin-bottom:14px;">تحقق من الرابط والاتصال ثم أعد المحاولة.</div>' +
      (canRetry ? '<button id="' + messageId + '-retry" style="border:0;border-radius:8px;padding:10px 18px;background:#2fa9dc;color:white;cursor:pointer;font-family:inherit;font-size:14px;">إعادة المحاولة</button>' : '') +
      '</div>';
    var retry = document.getElementById(messageId + '-retry');
    if (retry) retry.onclick = function() {
      recoveryAttempts = 0;
      clearRecoveryTimer();
      attach(0);
    };
  }

  function showAudioStartPrompt(video, start, isCurrent) {
    var box = document.getElementById(messageId);
    if (!box) return;
    clearWaitingTimer();
    box.style.display = 'flex';
    box.style.background = 'rgba(0, 0, 0, 0.48)';
    box.style.pointerEvents = 'auto';
    box.innerHTML = '';

    var prompt = document.createElement('div');
    prompt.style.display = 'flex';
    prompt.style.flexDirection = 'column';
    prompt.style.alignItems = 'center';
    prompt.style.gap = '14px';

    var label = document.createElement('div');
    label.textContent = 'اضغط تشغيل لبدء القناة بالصوت';
    label.style.fontWeight = '700';
    label.style.fontSize = '16px';

    var playButton = document.createElement('button');
    playButton.type = 'button';
    playButton.textContent = '▶ تشغيل البث';
    playButton.setAttribute('aria-label', 'تشغيل البث بالصوت');
    playButton.style.border = '0';
    playButton.style.borderRadius = '999px';
    playButton.style.padding = '12px 22px';
    playButton.style.background = '#2fa9dc';
    playButton.style.color = '#fff';
    playButton.style.fontFamily = 'Almarai, Arial, sans-serif';
    playButton.style.fontSize = '16px';
    playButton.style.fontWeight = '700';
    playButton.style.cursor = 'pointer';
    playButton.style.boxShadow = '0 4px 16px rgba(0,0,0,.35)';
    playButton.addEventListener('click', function(event) {
      event.stopPropagation();
      if (!isCurrent()) return;
      playButton.disabled = true;
      playButton.textContent = 'جار تشغيل القناة…';
      video.muted = false;
      video.volume = 1;
      start();
    });

    prompt.appendChild(label);
    prompt.appendChild(playButton);
    box.appendChild(prompt);
  }

  function clearWaitingTimer() {
    if (waitingTimer) {
      window.clearTimeout(waitingTimer);
      waitingTimer = null;
    }
  }

  function clearRecoveryTimer() {
    if (recoveryTimer) {
      window.clearTimeout(recoveryTimer);
      recoveryTimer = null;
    }
  }


  function cleanupOldInstances(video) {
    clearWaitingTimer();
    clearRecoveryTimer();
    if (video._mpegtsPlayer) {
      try {
        video._mpegtsPlayer.pause();
        video._mpegtsPlayer.unload();
        video._mpegtsPlayer.detachMediaElement();
        video._mpegtsPlayer.destroy();
      } catch(e){}
      video._mpegtsPlayer = null;
    }
    if (video._streamliveHls) {
      try {
        video._streamliveHls.stopLoad();
        video._streamliveHls.detachMedia();
        video._streamliveHls.destroy();
      } catch(e){}
      video._streamliveHls = null;
    }
    video.pause();
    video.removeAttribute('src');
    try { video.load(); } catch(e){}
  }

  function stop() {
    generation++;
    if (!attachedVideo) return;
    attachedVideo.removeEventListener('streamlive-stop', stop);
    attachedVideo.onerror = attachedVideo.onplaying = attachedVideo.onended =
      attachedVideo.onstalled = attachedVideo.onwaiting = null;
    cleanupOldInstances(attachedVideo);
    attachedVideo = null;
  }

  function attach(attempt) {
    var video = document.getElementById(targetId);
    if (video && video.dataset.streamliveVersion !== '$version') return;
    if (!video || (attempt < 50 &&
        ((isTs && !window.mpegts) || (isHls && !window.Hls)))) {
      if (attempt < 80) window.setTimeout(function() { attach(attempt + 1); }, 100);
      return;
    }

    stop();
    document.querySelectorAll('video[id^="streamlive-video-"]').forEach(function(other) {
      if (other !== video) other.dispatchEvent(new Event('streamlive-stop'));
    });
    attachedVideo = video;
    attachedVideo.addEventListener('streamlive-stop', stop);
    var playingGeneration = ++generation;
    var waitingForGesture = false;
    var playRequest = 0;
    setMessage('', false);

    function isCurrent() {
      return video.isConnected && generation === playingGeneration &&
        video.dataset.streamliveVersion === '$version';
    }

    function recover(reason) {
      if (!isCurrent()) return;
      // Invalidate the pending play promise and transport callbacks before teardown.
      generation++;
      cleanupOldInstances(video);
      var limited = reason === 'limit';
      if (!isLiveContent || recoveryAttempts >= (limited ? 8 : 5)) {
        setMessage(limited ? 'عدد الاتصالات المتزامنة مكتمل'
          : (isLiveContent ? 'تعذر تحميل البث المباشر حالياً' : 'تعذّر تشغيل الفيديو في هذا المتصفح'), true);
        return;
      }
      recoveryAttempts++;
      setMessage(limited ? 'عدد الاتصالات المتزامنة مكتمل، جارٍ انتظار توفر الاتصال…'
        : 'انقطع الاتصال، جارٍ إعادة الاتصال بالبث المباشر…', false);
      recoveryTimer = window.setTimeout(function() {
        if (attachedVideo === video && video.isConnected) attach(0);
      }, limited ? 15000 : Math.min(1000 * Math.pow(2, recoveryAttempts - 1), 12000));
    }

    function watchProgress() {
      if (!isLiveContent || !isCurrent() || waitingForGesture || waitingTimer) return;
      var position = video.currentTime;
      waitingTimer = window.setTimeout(function() {
        waitingTimer = null;
        if (isCurrent() && !waitingForGesture &&
            (video.readyState < 2 || video.paused || video.currentTime <= position)) {
          recover('stall');
        }
      }, 12000);
    }

    function startLive() {
      if (!isCurrent()) return;
      waitingForGesture = false;
      clearWaitingTimer();
      watchProgress();
      var request = ++playRequest;
      function rejected(error) {
        if (!isCurrent() || request !== playRequest) return;
        if (error && error.name === 'NotAllowedError') {
          waitingForGesture = true;
          showAudioStartPrompt(video, startLive, isCurrent);
        } else {
          recover('playback');
        }
      }
      try {
        var promise = video.play();
        if (promise && promise.catch) promise.catch(rejected);
      } catch (error) {
        rejected(error);
      }
    }

    video.onerror = function() { recover('media'); };
    video.onstalled = video.onwaiting = watchProgress;
    video.onended = function() { if (isLiveContent) recover('ended'); };
    video.onplaying = function() {
      if (!isCurrent() || video.paused || video.readyState < 2) return;
      waitingForGesture = false;
      clearWaitingTimer();
      recoveryAttempts = 0;
      setMessage('', false);
    };

    try {
      if (isTs && window.mpegts && window.mpegts.isSupported()) {
        // Upstream loader errors can contain the full account-specific stream URL.
        window.mpegts.LoggingControl.enableAll = false;
        var player = window.mpegts.createPlayer({
          type: 'mse',
          isLive: isLiveContent,
          url: source
        }, {
          enableWorker: true,
          lazyLoad: false,
          liveBufferLatencyChasing: false,
          enableStashBuffer: true,
          stashInitialSize: 384 * 1024,
          autoCleanupSourceBuffer: true
        });
        video._mpegtsPlayer = player;
        player.on(window.mpegts.Events.ERROR, function(type, detail, info) {
          var status = Number(info && (info.statusCode || info.status || info.code) || 0);
          recover(status === 429 ? 'limit' : 'mpegts');
        });
        player.attachMediaElement(video);
        player.load();
        if (isLiveContent) startLive();
        return;
      }

      if (isHls && window.Hls && window.Hls.isSupported()) {
        var hls = new window.Hls({enableWorker: true, lowLatencyMode: true, backBufferLength: 60});
        video._streamliveHls = hls;
        hls.on(window.Hls.Events.MANIFEST_PARSED, function() {
          if (isLiveContent) startLive();
        });
        hls.on(window.Hls.Events.ERROR, function(event, data) {
          if (!data || !data.fatal) return;
          var status = Number(data.response && (data.response.code || data.response.status) || 0);
          recover(status === 429 ? 'limit' : 'hls');
        });
        hls.loadSource(source);
        hls.attachMedia(video);
        watchProgress();
        return;
      }

      video.src = source;
      if (isLiveContent) startLive();
    } catch (error) {
      recover('player');
    }
  }

  attach(0);
})();
''';
      html.document.body?.append(script);
      script.remove();
    }

    runAttachScript();
  }

  void _cleanup() {
    final video = _video;
    if (video == null) return;
    video.dataset.remove('streamliveVersion');
    video.dispatchEvent(html.Event('streamlive-stop'));
    _video = null;
  }

  @override
  void didUpdateWidget(covariant WebHlsPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      final video = _video;
      if (video != null) {
        _attachPlayer(video);
      }
    }
  }

  @override
  void dispose() {
    _cleanup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
