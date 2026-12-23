/// Script que roda dentro da página oficial. Lê o estado do player e repassa comandos.
/// Não lê senhas nem envia cookies para fora da página.
enum Bridge {
    static let handler = "yume"
    static let source = #"""
    (() => {
      if (location.host !== 'music.youtube.com' || window.__yume) return;
      const B = window.__yume = { volume: null, shuffleFor: null };
      const mp = () => document.querySelector('#movie_player');
      const store = () => { try { return document.querySelector('#queue').queue.store.store.getState(); } catch { return null; } };
      const text = t => (t && t.runs || []).map(r => r.text).join('');
      const unwrap = i => i.playlistPanelVideoRenderer || i.playlistPanelVideoWrapperRenderer?.primaryRenderer?.playlistPanelVideoRenderer;
      const thumb = r => (r?.thumbnail?.thumbnails || []).at(-1)?.url || '';
      const likeOf = (s, r) => s?.likeStatus?.videos?.[r?.videoId] ||
        (r?.menu?.menuRenderer?.topLevelButtons || []).map(b => b.likeButtonRenderer?.likeStatus).find(Boolean) || '';
      // O site tem duas versões da barra. Na clássica usamos o método do componente, que existe
      // mesmo antes dos botões; na nova, o primeiro botão é o aleatório e o último é o repetir.
      const toggle = (method, end) => {
        const bar = document.querySelector('ytmusic-player-bar');
        if (bar?.[method]) return bar[method]();
        const buttons = [...document.querySelectorAll('ytmusic-wiz-player-controls .ytmusicPlayerControlsMainControls button')];
        buttons.at(end)?.click();
      };
      // Durante a troca de faixa o player pode ignorar o comando: insiste até o estado mudar.
      const switchMode = (read, method, end, tries = 6) => {
        const before = read();
        toggle(method, end);
        setTimeout(() => { if (read() === before && tries > 1) switchMode(read, method, end, tries - 1); }, 300);
      };
      const shuffle = () => switchMode(() => store()?.queue?.shuffleEnabled, 'onShuffleButtonClick', 0);

      // O WebKit pausa vídeos que saem da tela. Se ninguém pediu pausa, a música continua.
      let playingAt = 0, keepUntil = 0;
      const resume = () => { if (Date.now() < keepUntil && document.querySelector('#movie_player video')?.paused) mp()?.playVideo(); };
      const keepPlaying = () => {
        if (Date.now() - playingAt > 1500) return;
        keepUntil = Date.now() + 2500;
        for (const ms of [0, 150, 500, 1200, 2200]) setTimeout(resume, ms);
      };
      document.addEventListener('visibilitychange', keepPlaying);
      document.addEventListener('pause', () => setTimeout(resume, 50), true);

      B.ready = () => !!(window.ytcfg?.get('INNERTUBE_CONTEXT') && document.querySelector('ytmusic-app') && mp()?.getPlayerState);
      B.play = (videoId, playlistId, shuffle) => {
        B.shuffleFor = shuffle ? videoId : null;
        const watchEndpoint = { videoId };
        if (playlistId) watchEndpoint.playlistId = playlistId;
        document.querySelector('ytmusic-app').dispatchEvent(new CustomEvent('yt-navigate',
          { bubbles: true, composed: true, detail: { endpoint: { watchEndpoint } } }));
      };
      B.command = (name, value) => {
        const p = mp(); if (!p) return;
        if (name === 'play') p.playVideo();
        if (name === 'pause') { playingAt = keepUntil = 0; p.pauseVideo(); }
        if (name === 'next') p.nextVideo();
        if (name === 'previous') p.previousVideo();
        if (name === 'seek') p.seekTo(value, true);
        if (name === 'volume') { B.volume = value; p.setVolume(value); if (value > 0 && p.isMuted?.()) p.unMute(); }
        if (name === 'shuffle') shuffle();
        if (name === 'repeat') switchMode(() => store()?.queue?.repeatMode, 'onRepeatButtonClick', -1);
        if (name === 'video') {
          const t = document.querySelector('ytmusic-av-toggle');
          if (t && !t.hasAttribute('toggle-disabled')) value ? t.onVideoAvToggleTap?.() : t.onSongAvToggleTap?.();
        }
        if (name === 'jump') document.querySelectorAll('ytmusic-player-queue #contents > *')[value]
          ?.querySelector('ytmusic-play-button-renderer')?.click();
        setTimeout(tick, 120);
      };

      // Mostra só o vídeo do player oficial (e os controles de anúncio), sem o resto da página.
      B.isolate = on => {
        keepPlaying();
        let st = document.getElementById('yume-css');
        if (!st) {
          st = document.createElement('style'); st.id = 'yume-css';
          st.textContent = `
            html.yume-video, html.yume-video body { background: #000 !important; overflow: hidden !important }
            html.yume-video body * { visibility: hidden !important }
            html.yume-video #movie_player, html.yume-video #movie_player * { visibility: visible !important }
            html.yume-video .yume-up { transform: none !important; translate: none !important; scale: none !important; rotate: none !important;
              animation: none !important; transition: none !important; filter: none !important; backdrop-filter: none !important; perspective: none !important;
              contain: none !important; container-type: normal !important; will-change: auto !important; opacity: 1 !important; clip-path: none !important; overflow: visible !important }
            html.yume-video #movie_player { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important;
              max-width: none !important; max-height: none !important; border-radius: 0 !important; z-index: 2147483647 !important }
            html.yume-video #movie_player video { position: fixed !important; left: 0 !important; top: 0 !important;
              width: 100vw !important; height: 100vh !important; object-fit: contain !important }
            html.yume-video #movie_player:not(.ad-showing) :is(.ytp-chrome-top, .ytp-chrome-bottom, .ytp-gradient-top, .ytp-gradient-bottom, .ytp-pause-overlay) { display: none !important }`;
          document.head.append(st);
        }
        document.querySelectorAll('.yume-up').forEach(e => e.classList.remove('yume-up'));
        document.documentElement.classList.toggle('yume-video', on);
        if (on) for (let e = mp()?.parentElement; e && e !== document.body; e = e.parentElement) e.classList.add('yume-up');
      };

      B.api = async (endpoint, body, query) => {
        const headers = { 'Content-Type': 'application/json', 'X-Origin': location.origin };
        const cookie = document.cookie.split('; ').find(c => /^(SAPISID|__Secure-3PAPISID)=/.test(c));
        if (cookie && ytcfg.get('LOGGED_IN')) {
          const sid = cookie.slice(cookie.indexOf('=') + 1), ts = Math.floor(Date.now() / 1000);
          const raw = new TextEncoder().encode(`${ts} ${sid} ${location.origin}`);
          const hash = [...new Uint8Array(await crypto.subtle.digest('SHA-1', raw))].map(b => b.toString(16).padStart(2, '0')).join('');
          headers['Authorization'] = `SAPISIDHASH ${ts}_${hash}`;
          headers['X-Goog-AuthUser'] = String(ytcfg.get('SESSION_INDEX') ?? 0);
          const page = ytcfg.get('DELEGATED_SESSION_ID'); if (page) headers['X-Goog-PageId'] = page;
        }
        const r = await fetch('/youtubei/v1/' + endpoint + '?prettyPrint=false' + (query || ''), {
          method: 'POST', credentials: 'include', headers,
          body: JSON.stringify({ context: ytcfg.get('INNERTUBE_CONTEXT'), ...body }) });
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return await r.text();
      };

      let lastState = '', lastQueue = '';
      const post = m => window.webkit.messageHandlers.yume.postMessage(m);
      function tick() {
        const p = mp(); if (!p?.getPlayerState) return;
        const video = document.querySelector('#movie_player video');
        if (video && !video.paused && !video.ended) playingAt = Date.now();
        const s = store(), q = s?.queue, items = (q?.items || []).map(unwrap);
        const cur = items[q?.selectedItemIndex], vd = p.getVideoData?.() || {}, md = navigator.mediaSession?.metadata;
        if (B.volume !== null && p.getVolume() !== B.volume) p.setVolume(B.volume);
        if (B.shuffleFor && B.shuffleFor === vd.video_id && items.length > 1) {
          B.shuffleFor = null; if (!q.shuffleEnabled) shuffle();
        }
        const av = document.querySelector('ytmusic-av-toggle'), ad = p.classList.contains('ad-showing');
        const same = !!cur && cur.videoId === vd.video_id;
        const state = { type: 'state', videoID: vd.video_id || '',
          title: (same && text(cur.title)) || md?.title || vd.title || '',
          artist: (same && text(cur.shortBylineText)) || md?.artist || vd.author || '',
          album: md?.album || '', artwork: (md?.artwork || []).at(-1)?.src || thumb(cur),
          artistID: same ? (cur.longBylineText?.runs || []).map(r => r.navigationEndpoint?.browseEndpoint?.browseId).find(i => i?.startsWith('UC')) || '' : '',
          like: same ? likeOf(s, cur) : '',
          time: p.getCurrentTime?.() || 0, duration: p.getDuration?.() || 0, status: ad ? (video?.paused ? 2 : 1) : p.getPlayerState(),
          volume: p.getVolume(), ad, byline: same ? text(cur.longBylineText) : '',
          hasVideo: !!vd.video_id && !!av && (av.hasAttribute('selected-item-has-video') || !av.hasAttribute('toggle-disabled')),
          index: q?.selectedItemIndex ?? 0, repeat: q?.repeatMode || 'NONE', shuffle: !!q?.shuffleEnabled,
          codec: vd.video_id ? (p.getStatsForNerds?.().codecs || '') : '' };
        const a = JSON.stringify(state); if (a !== lastState) { lastState = a; post(state); }
        const list = items.map(r => ({ videoID: r?.videoId || '', title: text(r?.title), artist: text(r?.shortBylineText),
          artwork: thumb(r), duration: text(r?.lengthText) }));
        const b = JSON.stringify(list); if (b !== lastQueue) { lastQueue = b; post({ type: 'queue', items: list }); }
      }
      setInterval(tick, 500);
    })();
    """#
}
