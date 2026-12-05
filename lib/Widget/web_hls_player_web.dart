// ignore_for_file: avoid_web_libraries_in_flutter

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
    final urlJson = jsonEncode(widget.url);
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
  var waitingForUserGesture = false;

  // إيقاف أي مشغل فيديو آخر فوراً لمنع التداخل الصوتي تماماً
  try {
    document.querySelectorAll('video').forEach(function(v) {
      if (v.id !== targetId) {
        if (v._mpegtsPlayer) {
          try { v._mpegtsPlayer.destroy(); } catch(e){}
          v._mpegtsPlayer = null;
        }
        if (v._streamliveHls) {
          try { v._streamliveHls.destroy(); } catch(e){}
          v._streamliveHls = null;
        }
        v.pause();
        v.removeAttribute('src');
        try { v.load(); } catch(e){}
      }
    });
  } catch(e){}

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

  function showAudioStartPrompt(video) {
    var box = document.getElementById(messageId);
    if (!box) return;
    clearWaitingTimer();
    waitingForUserGesture = true;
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
      playButton.disabled = true;
      playButton.textContent = 'جار تشغيل القناة…';
      video.muted = false;
      video.volume = 1;
      var playPromise = video.play();
      if (playPromise && playPromise.then) {
        playPromise.then(function() {
          waitingForUserGesture = false;
          clearWaitingTimer();
          clearRecoveryTimer();
          recoveryAttempts = 0;
          setMessage('', false);
          armWaitingTimer(video);
        }).catch(function() {
          waitingForUserGesture = true;
          playButton.disabled = false;
          playButton.textContent = 'إعادة محاولة التشغيل';
          label.textContent = 'تعذّر بدء البث، اضغط لإعادة المحاولة';
        });
      } else {
        waitingForUserGesture = false;
        setMessage('', false);
      }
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

  function scheduleRecovery(video, activePlayer, reason) {
    if (recoveryTimer) return;
    var isConnectionLimit = reason === 'limit';
    var maximumAttempts = isConnectionLimit ? 8 : 5;
    if (recoveryAttempts >= maximumAttempts) {
      setMessage(
        isConnectionLimit
          ? 'عدد الاتصالات المتزامنة مكتمل. أعد المحاولة بعد إغلاق البث على جهاز آخر.'
          : 'تعذر تحميل البث المباشر حالياً',
        true
      );
      return;
    }

    recoveryAttempts++;
    var delay = isConnectionLimit
      ? 15000
      : Math.min(1000 * Math.pow(2, recoveryAttempts - 1), 12000);
    console.warn('Recovering live stream:', reason, 'attempt', recoveryAttempts);
    setMessage(
      isConnectionLimit
        ? 'عدد الاتصالات المتزامنة مكتمل، جارٍ انتظار توفر الاتصال…'
        : 'انقطع الاتصال، جارٍ إعادة الاتصال بالبث المباشر…',
      false
    );
    recoveryTimer = window.setTimeout(function() {
      recoveryTimer = null;
      if (!video || !video.isConnected) return;
      // A 429 manifest failure leaves hls.js in a fatal state; startLoad alone
      // does not reliably request that manifest again. Recreate the player so
      // it retries cleanly once an account connection becomes available.
      if (reason === 'limit') {
        attach(0);
        return;
      }
      if (activePlayer && activePlayer === video._streamliveHls) {
        try {
          if (reason === 'media' && activePlayer.recoverMediaError) {
            activePlayer.recoverMediaError();
          } else if (activePlayer.startLoad) {
            activePlayer.startLoad(-1);
          } else {
            attach(0);
          }
        } catch(e) {
          attach(0);
        }
      } else {
        attach(0);
      }
    }, delay);
  }

  function armWaitingTimer(video) {
    clearWaitingTimer();
    waitingTimer = window.setTimeout(function() {
      if (waitingForUserGesture) return;
      if (!video || video.readyState < 2) {
        scheduleRecovery(video, video._streamliveHls || video._mpegtsPlayer, 'stall');
      }
    }, 12000);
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

  function attach(attempt) {
    var video = document.getElementById(targetId);
    if (!video) {
      if (attempt < 80) {
        window.setTimeout(function() { attach(attempt + 1); }, 100);
      }
      return;
    }
    var isTs = source.indexOf('.ts') !== -1;
    var isHls = source.indexOf('.m3u8') !== -1;

    if (isTs && !window.mpegts && attempt < 50) {
      window.setTimeout(function() { attach(attempt + 1); }, 100);
      return;
    }
    if (isHls && !window.Hls && attempt < 50) {
      window.setTimeout(function() { attach(attempt + 1); }, 100);
      return;
    }

    setMessage('', false);
    cleanupOldInstances(video);

    video.onerror = function() {
      console.warn('Video error occurred for:', source);
      if (!isLiveContent) {
        setMessage('تعذّر تشغيل الفيديو في هذا المتصفح', false);
        return;
      }
      scheduleRecovery(video, video._streamliveHls || video._mpegtsPlayer, 'video');
    };
    video.onstalled = function() {
      armWaitingTimer(video);
    };
    video.onwaiting = function() {
      armWaitingTimer(video);
    };
    video.oncanplay = function() {
      clearWaitingTimer();
      if (!waitingForUserGesture) setMessage('', false);
    };
    video.onplaying = function() {
      waitingForUserGesture = false;
      clearWaitingTimer();
      clearRecoveryTimer();
      recoveryAttempts = 0;
      setMessage('', false);
    };

    var isTs = source.indexOf('.ts') !== -1;
    var isHls = source.indexOf('.m3u8') !== -1;

    // 1. بث مباشر بصيغة TS باستخدام mpegts.js (أسرع وأدق استجابة دون تقطيع)
    if (isTs && window.mpegts && window.mpegts.isSupported()) {
      try {
        var player = window.mpegts.createPlayer({
          type: 'mse',
          isLive: true,
          url: source
        }, {
          enableWorker: true,
          lazyLoad: false,
          // Keep a small network jitter buffer. Aggressive latency chasing
          // combined with no stash buffer caused visible jumps and torn frames.
          liveBufferLatencyChasing: false,
          enableStashBuffer: true,
          stashInitialSize: 384 * 1024,
          autoCleanupSourceBuffer: true
        });
        video._mpegtsPlayer = player;
        player.attachMediaElement(video);
        player.load();
        if (!isLiveContent) {
          video.controls = true;
          video.muted = false;
          player.on(window.mpegts.Events.ERROR, function(type, detail, info) {
            console.warn('mpegts error:', type, detail, info);
            var statusCode = Number(info && (info.statusCode || info.status || info.code) || 0);
            scheduleRecovery(video, player, statusCode === 429 ? 'limit' : 'mpegts');
          });
          return;
        }
        var playPromise = player.play();
        if (playPromise && playPromise.catch) {
          playPromise.catch(function(err) {
            console.log('Autoplay with sound requires a user gesture:', err);
            video.muted = false;
            showAudioStartPrompt(video);
          });
        }
        player.on(window.mpegts.Events.ERROR, function(type, detail, info) {
          console.warn('mpegts error:', type, detail, info);
          var statusCode = Number(info && (info.statusCode || info.status || info.code) || 0);
          scheduleRecovery(video, player, statusCode === 429 ? 'limit' : 'mpegts');
        });
        armWaitingTimer(video);
        return;
      } catch(e) {
        console.error('Error starting mpegts:', e);
      }
    }

    // 2. إذا كانت الصيغة HLS (.m3u8)
    if (isHls && window.Hls && window.Hls.isSupported()) {
      try {
        var hls = new window.Hls({
          enableWorker: true,
          lowLatencyMode: true,
          backBufferLength: 60
        });
        video._streamliveHls = hls;
        hls.loadSource(source);
        hls.attachMedia(video);
        hls.on(window.Hls.Events.MANIFEST_PARSED, function() {
          if (!isLiveContent) {
            video.controls = true;
            video.muted = false;
            return;
          }
          armWaitingTimer(video);
          video.play().catch(function(){
            video.muted = false;
            showAudioStartPrompt(video);
          });
        });
        hls.on(window.Hls.Events.ERROR, function(event, data) {
          if (!data) return;
          if (data.fatal) {
            var statusCode = Number(data.response && (data.response.code || data.response.status) || 0);
            console.warn('Hls fatal error:', data.details, 'status', statusCode || 'unknown');
            var mediaErrorType = window.Hls.ErrorTypes && window.Hls.ErrorTypes.MEDIA_ERROR;
            var reason = statusCode === 429
              ? 'limit'
              : (data.type === mediaErrorType ? 'media' : 'network');
            scheduleRecovery(video, hls, reason);
          }
        });
        return;
      } catch(e) {
        console.error('Error starting HLS:', e);
      }
    }

    // 3. Safari can play HLS natively. Keep live streams auto-playing; for
    // MP4/VOD let the browser's native controls start and control playback.
    video.src = source;
    if (!isTs && !isHls) {
      video.controls = true;
      video.muted = false;
      clearWaitingTimer();
      if (isLiveContent) {
        var extensionlessLivePlay = video.play();
        if (extensionlessLivePlay && extensionlessLivePlay.catch) {
          extensionlessLivePlay.catch(function() {
            showAudioStartPrompt(video);
          });
        }
      }
      return;
    }
    armWaitingTimer(video);
    var p = video.play();
    if (p && p.catch) {
      p.catch(function() {
        video.muted = false;
        showAudioStartPrompt(video);
      });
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
    final video = html.document.getElementById(_elementId);
    if (video != null) {
      try {
        final js = '''
(function() {
  var v = document.getElementById(${jsonEncode(_elementId)});
  if (v) {
    if (v._mpegtsPlayer) {
      try {
        v._mpegtsPlayer.pause();
        v._mpegtsPlayer.unload();
        v._mpegtsPlayer.detachMediaElement();
        v._mpegtsPlayer.destroy();
      } catch(e){}
      v._mpegtsPlayer = null;
    }
    if (v._streamliveHls) {
      try {
        v._streamliveHls.stopLoad();
        v._streamliveHls.detachMedia();
        v._streamliveHls.destroy();
      } catch(e){}
      v._streamliveHls = null;
    }
    v.pause();
    v.removeAttribute('src');
    try { v.load(); } catch(e){}
  }
})();
''';
        final script = html.ScriptElement()..text = js;
        html.document.body?.append(script);
        script.remove();
      } catch (_) {}
    }
  }

  @override
  void didUpdateWidget(covariant WebHlsPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      final video = html.document.getElementById(_elementId);
      if (video is html.VideoElement) {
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
