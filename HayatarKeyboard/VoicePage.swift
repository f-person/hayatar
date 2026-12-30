/// The page the keyboard hosts to listen and to recognise speech: it reads the engine (tinyasr, WebAssembly) and the
/// model from the keyboard, hears the microphone at 16 kHz and tells the keyboard the words.
/// `#recording` makes it hear the keyboard's test recording in the microphone's place.
enum VoicePage {
    static let html = #"""
    <!doctype html><meta charset="utf-8"><script>
    const say = (kind, detail) => window.webkit.messageHandlers.voice.postMessage([kind, String(detail ?? '')]);
    const language = new URLSearchParams(location.search).get('language');
    const samplesPerPiece = 640;
    let engine, models = 0, session = 0, stream, context, pieces = 0;
    // What the microphone hears while the engine and the model are still being read; null once they are.
    let heardEarly = [];

    const bytes = () => new Uint8Array(engine.memory.buffer);
    function text(pointer) {
      if (!pointer) return '';
      const memory = bytes();
      let end = pointer;
      while (memory[end]) end++;
      return new TextDecoder().decode(memory.slice(pointer, end));
    }
    function inEngine(data) {
      const pointer = engine.tinyasr_alloc(data.length);
      bytes().set(data, pointer);
      return pointer;
    }
    async function file(name) {
      const response = await fetch(name);
      if (!response.ok) throw new Error(name + ' is missing');
      return response;
    }
    async function unpacked(name) {
      const packed = (await file(name)).body.pipeThrough(new DecompressionStream('gzip'));
      return new Uint8Array(await new Response(packed).arrayBuffer());
    }

    async function loadEngine() {
      const code = await (await file('tinyasr.wasm')).arrayBuffer();
      engine = (await WebAssembly.instantiate(code, { env: { now: () => performance.now() / 1000 } })).instance.exports;
      const model = await unpacked('ka-hy.tzf.gz'), detector = await unpacked('silero_vad.onnx.gz');
      const modelPointer = inEngine(model), detectorPointer = inEngine(detector), error = engine.tinyasr_alloc(512);
      bytes()[error] = 0;
      models = engine.tinyasr_load(modelPointer, model.length, detectorPointer, detector.length, error, 512);
      engine.tinyasr_dealloc(modelPointer, model.length);
      engine.tinyasr_dealloc(detectorPointer, detector.length);
      if (!models) throw new Error(text(error) || 'the speech model could not be read');
      const languageCode = new TextEncoder().encode(language + '\0'), languagePointer = inEngine(languageCode);
      bytes()[error] = 0;
      // Beam 1: the pass over a finished sentence is greedy, a fifth faster in WebAssembly than the default of 4.
      session = engine.tinyasr_session_new(models, languagePointer, engine.tinyasr_clock(), 1, 0, error, 512);
      engine.tinyasr_dealloc(languagePointer, languageCode.length);
      if (!session) throw new Error(text(error) || 'recognition could not start');
      engine.tinyasr_dealloc(error, 512);
    }

    // A word comes with a space before it unless the engine joins it to the one before.
    const joined = words => words.map(word => (word.join ? '' : ' ') + word.text).join('');
    function tell(events) {
      for (const event of JSON.parse(events)) {
        if (event.type === 'commit') say('commit', joined(event.words));
        else if (event.type === 'partial') say('partial', joined(event.open.concat(event.tail)));
      }
    }
    function hear(samples) {
      if (++pieces % 3 == 0) say('level', samples.reduce((peak, sample) => Math.max(peak, Math.abs(sample)), 0).toFixed(4));
      if (heardEarly) heardEarly.push(samples);
      if (!session) return;
      const pointer = engine.tinyasr_alloc(samples.length * 4);
      new Float32Array(engine.memory.buffer, pointer, samples.length).set(samples);
      const events = text(engine.tinyasr_session_push(session, pointer, samples.length));
      engine.tinyasr_dealloc(pointer, samples.length * 4);
      tell(events);
    }
    function hearWhatCameEarly() {
      const early = heardEarly;
      heardEarly = null;
      early.forEach(hear);
    }
    window.stopListening = async () => {
      stream?.getTracks().forEach(track => track.stop());
      context?.close();
      await engineLoaded.catch(() => {});
      if (session) {
        tell(text(engine.tinyasr_session_finish(session)));
        engine.tinyasr_session_free(session);
        session = 0;
      }
      say('finished');
    };

    // tinyasr's own resampler (its web demo, Apache 2.0): linear interpolation over a 3-tap average, to 16 kHz.
    const resampler = `class Resampler extends AudioWorkletProcessor{constructor(){super();this.r=sampleRate/16000;this.t=0;this.p=0;this.q=0;this.o=[]}
    process(i){const c=i[0][0];if(!c)return true;const r=this.r,n=c.length,x=new Float32Array(n);
    for(let j=0;j<n;j++){const a=j>0?c[j-1]:this.p,b=c[j],d=j+1<n?c[j+1]:c[j];x[j]=r>=2?(a+b+d)/3:b}
    let t=this.t;while(t<n-1){const k=Math.floor(t),f=t-k,a=k<0?this.q:x[k];this.o.push(a+(x[k+1]-a)*f);t+=r}
    this.t=t-n;this.p=c[n-1];this.q=x[n-1];
    if(this.o.length>=640){const o=Float32Array.from(this.o);this.o=[];this.port.postMessage(o,[o.buffer])}return true}}
    registerProcessor("resampler",Resampler)`;
    async function hearMicrophone() {
      if (!navigator.mediaDevices) throw new Error('this page may not ask for a microphone');
      // The model was trained on raw sound, so the browser's own cleaning stays off.
      stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
      stream.getAudioTracks()[0].onended = () => say('failed', 'the microphone was taken away');
      context = new AudioContext();
      await context.audioWorklet.addModule(URL.createObjectURL(new Blob([resampler], { type: 'text/javascript' })));
      const node = new AudioWorkletNode(context, 'resampler');
      node.port.onmessage = event => hear(event.data);
      context.createMediaStreamSource(stream).connect(node);
      if (context.state === 'suspended') await context.resume();
    }
    // A timer would do, but WebKit slows the timers of a page nobody sees to one a second.
    const untilMessagesAreRead = () => new Promise(resolve => {
      const channel = new MessageChannel();
      channel.port1.onmessage = resolve;
      channel.port2.postMessage(0);
    });
    // `#recording-realtime` hears it at the pace of speech; otherwise as fast as the engine takes it.
    async function hearRecording() {
      const recording = new Int16Array(await (await file('test-audio.pcm')).arrayBuffer());
      const samples = Float32Array.from(recording, sample => sample / 32768);
      const atSpeechPace = location.hash === '#recording-realtime', started = performance.now();
      let slowestPiece = 0, furthestBehind = 0;
      const progress = heardSeconds => say('progress', Math.round(heardSeconds) + ' s heard in ' + Math.round(performance.now() - started)
        + ' ms, slowest piece ' + Math.round(slowestPiece) + ' ms, furthest behind ' + Math.round(furthestBehind) + ' ms, engine '
        + Math.round(engine.memory.buffer.byteLength / 1048576) + ' MB');
      for (let start = 0, piece = 1; start < samples.length; start += samplesPerPiece, piece++) {
        const before = performance.now();
        hear(samples.subarray(start, start + samplesPerPiece));
        slowestPiece = Math.max(slowestPiece, performance.now() - before);
        const heardSeconds = (start + samplesPerPiece) / 16000;
        if (piece % 1500 == 0) progress(heardSeconds);
        const ahead = started + heardSeconds * 1000 - performance.now();
        furthestBehind = Math.max(furthestBehind, -ahead);
        if (atSpeechPace) { if (ahead > 0) await untilSpeechCatchesUp(started + heardSeconds * 1000); }
        else if (piece % 25 == 0) await untilMessagesAreRead();
      }
      progress(samples.length / 16000);
      window.stopListening();
    }
    async function untilSpeechCatchesUp(time) {
      while (performance.now() < time) await untilMessagesAreRead();
    }

    const started = performance.now();
    const engineLoaded = loadEngine().then(() => {
      say('loaded', Math.round(performance.now() - started) + ' ms, isolated ' + self.crossOriginIsolated + ', memory '
          + Math.round(engine.memory.buffer.byteLength / 1048576) + ' MB');
      hearWhatCameEarly();
    });
    (async () => {
      try {
        // The microphone opens at once and is heard from the first word; the engine catches up when it is read.
        if (location.hash.startsWith('#recording')) { say('listening'); await engineLoaded; await hearRecording(); }
        else { await hearMicrophone(); say('listening'); await engineLoaded; }
      } catch (error) {
        say('failed', (error.name ? error.name + ': ' : '') + error.message);
      }
    })();
    </script>
    """#
}
