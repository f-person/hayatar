/// The page the keyboard hosts to listen and to recognise speech. The page itself only hears the microphone at
/// 16 kHz and passes messages; the engine (tinyasr, WebAssembly) runs on a thread of its own with helper threads
/// beside it, reads the model from the keyboard and tells the words. `?threads=` is the number of threads the
/// engine may use; `#recording` makes the page hear the keyboard's test recording in the microphone's place.
/// The threading follows tinyasr's web demo (Apache 2.0).
enum VoicePage {
    /// The engine's own thread. Its script has an address of its own, as the helpers' has: WebKit gives threads only
    /// to a script that comes with the page's isolation, which one made up inside the page does not.
    static let engineScript = #"""
    let engine, memory, models = 0, session = 0, error = 0, language, helperCount = 0, control, runTask, slowestPiece = 0;
    const spinsBeforeSleeping = 2000;
    const tell = (kind, detail) => postMessage([kind, String(detail ?? '')]);
    const bytes = () => new Uint8Array(memory.buffer);
    function text(pointer) {
      if (!pointer) return '';
      const all = bytes();
      let end = pointer;
      while (all[end]) end++;
      return new TextDecoder().decode(all.slice(pointer, end));
    }
    function inEngine(data) {
      const pointer = engine.tinyasr_alloc(data.length);
      bytes().set(data, pointer);
      return pointer;
    }
    async function file(address) {
      const response = await fetch(address);
      if (!response.ok) throw new Error(address.split('/').pop() + ' is missing');
      return response;
    }
    async function unpacked(address) {
      const packed = (await file(address)).body.pipeThrough(new DecompressionStream('gzip'));
      return new Uint8Array(await new Response(packed).arrayBuffer());
    }

    // One step of the engine split over this thread and the helpers: each takes the next part until none is left.
    function parallelFor(count, task, context) {
      control[1] = count; control[4] = task; control[5] = context;
      Atomics.store(control, 2, 0); Atomics.store(control, 3, 0);
      Atomics.add(control, 0, 1); Atomics.notify(control, 0);
      for (;;) { const part = Atomics.add(control, 2, 1); if (part >= count) break; runTask(task, context, part); }
      for (let spins = 0, done; (done = Atomics.load(control, 3)) < helperCount; spins++) {
        if (spins > spinsBeforeSleeping) Atomics.wait(control, 3, done, 1);
      }
    }
    async function instantiate(request) {
      const now = () => performance.now() / 1000;
      if (request.threads > 1 && self.crossOriginIsolated) {
        const helpers = [];
        try {
          memory = new WebAssembly.Memory({ initial: 1024, maximum: 16384, shared: true });
          // WebKit in an app has no SharedArrayBuffer to make; the memory of a WebAssembly module may be shared all the same.
          control = new Int32Array(new WebAssembly.Memory({ initial: 1, maximum: 1, shared: true }).buffer, 0, 16);
          const module = new WebAssembly.Module(await (await file(request.files + 'tinyasr-mt.wasm')).arrayBuffer());
          const threaded = new WebAssembly.Instance(module, { env: { memory, now, parallel_for: parallelFor } }).exports;
          runTask = threaded.tinyasr_web_task;
          const stackBytes = 1 << 20;
          await new Promise((resolve, reject) => {
            let started = 0;
            setTimeout(() => reject(new Error('the helper threads did not start')), 10000);
            for (let index = 1; index < request.threads; index++) {
              const helper = new Worker(request.files + 'helper.js');
              helpers.push(helper);
              helper.onerror = event => { event.preventDefault(); reject(new Error(event.message || 'a helper thread failed')); };
              helper.onmessage = () => { if (++started === request.threads - 1) resolve(); };
              helper.postMessage({ module, memory, control, spinsBeforeSleeping,
                stackTop: threaded.tinyasr_alloc(stackBytes) + stackBytes, threadStorage: threaded.tinyasr_alloc(threaded.__tls_size.value) });
            }
          });
          helperCount = helpers.length;
          return threaded;
        } catch (error) {
          helpers.forEach(helper => helper.terminate());
          helperCount = 0;
          tell('note', 'one thread, since ' + error);
        }
      }
      const single = new WebAssembly.Instance(new WebAssembly.Module(await (await file(request.files + 'tinyasr.wasm')).arrayBuffer()), { env: { now } }).exports;
      memory = single.memory;
      return single;
    }

    async function load(request) {
      const started = performance.now();
      engine = await instantiate(request);
      const model = await unpacked(request.files + 'ka-hy.tzf.gz'), detector = await unpacked(request.files + 'silero_vad.onnx.gz');
      const modelPointer = inEngine(model), detectorPointer = inEngine(detector);
      error = engine.tinyasr_alloc(512);
      bytes()[error] = 0;
      models = engine.tinyasr_load(modelPointer, model.length, detectorPointer, detector.length, error, 512);
      engine.tinyasr_dealloc(modelPointer, model.length);
      engine.tinyasr_dealloc(detectorPointer, detector.length);
      if (!models) throw new Error(text(error) || 'the speech model could not be read');
      if (helperCount) engine.tinyasr_set_parallel_for(models, engine.tinyasr_web_parallel_for(), 0, helperCount + 1);
      language = request.language;
      tell('loaded', Math.round(performance.now() - started) + ' ms, ' + (helperCount + 1) + ' threads of ' + request.threads + ' asked (isolated ' + self.crossOriginIsolated + '), engine '
        + Math.round(memory.buffer.byteLength / 1048576) + ' MB');
    }
    function start() {
      if (session) engine.tinyasr_session_free(session);
      const languageCode = new TextEncoder().encode(language + '\0'), languagePointer = inEngine(languageCode);
      bytes()[error] = 0;
      // Beam 1: the pass over a finished sentence is greedy, a fifth faster in WebAssembly than the default of 4.
      session = engine.tinyasr_session_new(models, languagePointer, engine.tinyasr_clock(), 1, 0, error, 512);
      engine.tinyasr_dealloc(languagePointer, languageCode.length);
      if (!session) throw new Error(text(error) || 'recognition could not start');
    }

    // A word comes with a space before it unless the engine joins it to the one before.
    const joined = words => words.map(word => (word.join ? '' : ' ') + word.text).join('');
    function tellWords(events) {
      for (const event of JSON.parse(events)) {
        if (event.type === 'commit') tell('commit', joined(event.words));
        else if (event.type === 'partial') tell('partial', joined(event.open.concat(event.tail)));
      }
    }
    function hear(samples) {
      if (!session) return;
      const before = performance.now();
      const pointer = engine.tinyasr_alloc(samples.length * 4);
      new Float32Array(memory.buffer, pointer, samples.length).set(samples);
      const events = text(engine.tinyasr_session_push(session, pointer, samples.length));
      engine.tinyasr_dealloc(pointer, samples.length * 4);
      tellWords(events);
      slowestPiece = Math.max(slowestPiece, performance.now() - before);
    }
    function finish() {
      if (session) {
        tellWords(text(engine.tinyasr_session_finish(session)));
        engine.tinyasr_session_free(session);
        session = 0;
      }
      tell('finished');
    }

    // Messages are answered in the order they came: what is heard while the engine is read waits for it and is lost to nobody.
    let last = Promise.resolve();
    onmessage = event => {
      const [kind, detail] = event.data;
      last = last.then(async () => {
        if (kind === 'load') await load(detail);
        else if (kind === 'start') start();
        else if (kind === 'hear') hear(detail);
        else if (kind === 'finish') finish();
        else if (kind === 'measure') tell('measured', detail + ' slowest piece ' + Math.round(slowestPiece) + ' ms, engine '
          + Math.round(memory.buffer.byteLength / 1048576) + ' MB');
      }).catch(error => tell('failed', (error.name ? error.name + ': ' : '') + error.message));
    };
    """#

    static let helperScript = #"""
    // A helper thread: the engine again on the shared memory, with a stack and thread storage of its own.
    onmessage = event => {
      const start = event.data;
      const engine = new WebAssembly.Instance(start.module, { env: { memory: start.memory, now: () => performance.now() / 1000,
        parallel_for: () => { throw new Error('a step inside a step'); } } }).exports;
      engine.__stack_pointer.value = start.stackTop;
      engine.__wasm_init_tls(start.threadStorage);
      postMessage('started');
      const control = start.control;
      let seen = 0;
      for (;;) {
        for (let spins = 0; Atomics.load(control, 0) === seen; spins++) if (spins > start.spinsBeforeSleeping) Atomics.wait(control, 0, seen);
        seen = Atomics.load(control, 0);
        const count = control[1], task = control[4], context = control[5];
        for (;;) { const part = Atomics.add(control, 2, 1); if (part >= count) break; engine.tinyasr_web_task(task, context, part); }
        Atomics.add(control, 3, 1); Atomics.notify(control, 3);
      }
    };
    """#

    /// Sleeps for the test recording, which is heard at the pace of speech: WebKit slows the timers of a page nobody sees to one a second.
    static let sleeperScript = #"""
    const never = new Int32Array(new WebAssembly.Memory({ initial: 1, maximum: 1, shared: true }).buffer, 0, 1);
    onmessage = event => { Atomics.wait(never, 0, 0, event.data); postMessage(0); };
    """#

    static let html = #"""
    <!doctype html><meta charset="utf-8"><script>
    const say = (kind, detail) => window.webkit.messageHandlers.voice.postMessage([kind, String(detail ?? '')]);
    const parameters = new URLSearchParams(location.search);
    const samplesPerPiece = 640;
    let stream, context, pieces = 0, measured = () => {};

    // The engine's thread starts with the page; the engine and the model are read at the first listening and kept for the next ones.
    const engineThread = new Worker('engine.js');
    engineThread.onerror = event => say('failed', event.message || 'the engine stopped');
    engineThread.onmessage = event => {
      const [kind, detail] = event.data;
      if (kind === 'measured') measured(detail);
      else say(kind, detail);
    };
    let isEngineAsked = false;
    function loadEngine() {
      isEngineAsked = true;
      engineThread.postMessage(['load', { files: new URL('.', location.href).href, language: parameters.get('language'),
        threads: Number(parameters.get('threads')) || 1 }]);
    }

    function hear(samples) {
      if (++pieces % 3 == 0) say('level', samples.reduce((peak, sample) => Math.max(peak, Math.abs(sample)), 0).toFixed(4));
      engineThread.postMessage(['hear', samples], [samples.buffer]);
    }
    window.stopListening = () => {
      stream?.getTracks().forEach(track => track.stop());
      context?.close();
      stream = context = undefined;
      engineThread.postMessage(['finish']);
    };

    // tinyasr's own resampler: linear interpolation over a 3-tap average, to 16 kHz.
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

    let sleeper;
    const sleep = milliseconds => new Promise(resolve => {
      sleeper ??= new Worker('sleeper.js');
      sleeper.onmessage = resolve;
      sleeper.postMessage(milliseconds);
    });
    // The engine answers once it has heard everything sent before the question.
    const engineMeasure = () => new Promise(resolve => { measured = resolve; engineThread.postMessage(['measure', '']); });
    // `#recording-realtime` hears the recording at the pace of speech; `#recording` as fast as the engine takes it.
    async function hearRecording() {
      const recording = new Int16Array(await (await fetch('test-audio.pcm')).arrayBuffer());
      const atSpeechPace = location.hash === '#recording-realtime', started = performance.now();
      let furthestBehind = 0;
      async function progress(heardSeconds) {
        const engine = await engineMeasure();
        furthestBehind = Math.max(furthestBehind, performance.now() - started - heardSeconds * 1000);
        say('progress', Math.round(heardSeconds) + ' s heard in ' + Math.round(performance.now() - started) + ' ms, furthest behind '
          + Math.round(furthestBehind) + ' ms,' + engine);
      }
      for (let start = 0, piece = 1; start < recording.length; start += samplesPerPiece, piece++) {
        hear(Float32Array.from(recording.subarray(start, start + samplesPerPiece), sample => sample / 32768));
        const heardSeconds = (start + samplesPerPiece) / 16000;
        if (piece % 1500 == 0) await progress(heardSeconds);
        const early = started + heardSeconds * 1000 - performance.now();
        if (atSpeechPace && early > 0) await sleep(early);
      }
      await progress(recording.length / 16000);
      window.stopListening();
    }

    // The microphone opens at once and is heard from the first word; the engine catches up when it is read.
    window.startListening = async tappedAt => {
      const reachedPage = Date.now() - tappedAt;
      try {
        if (!isEngineAsked) loadEngine();
        engineThread.postMessage(['start']);
        if (location.hash.startsWith('#recording')) { say('listening', reachedPage + ' ms to reach the page'); await hearRecording(); }
        else { await hearMicrophone(); say('listening', reachedPage + ' ms to reach the page, microphone open ' + (Date.now() - tappedAt)); }
      } catch (error) {
        say('failed', (error.name ? error.name + ': ' : '') + error.message);
      }
    };
    say('ready');
    </script>
    """#
}
