import { AuthService } from '../core/auth/auth.service';
import { CurrencyPipe } from '@angular/common';
import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { afterNextRender, ChangeDetectionStrategy, Component, DestroyRef, ElementRef, inject, signal, viewChild } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { Subscription, timeout } from 'rxjs';
import { Icon } from '../core/icons/icon';
import { I18nService } from '../core/i18n/i18n.service';
import { TranslatePipe } from '../core/i18n/translate.pipe';
import { CatalogService } from '../catalog/catalog.service';
import { Listing } from '../catalog/listing';
import { ListingSheet } from '../catalog/listing-sheet/listing-sheet';

interface Suggestion { id: string; name: string; location: string; price: number; imageUrl: string; pricing: string | null; }
interface SearchResult { kind: 'stay' | 'experience' | 'dates' | 'clarify' | 'chat'; reply?: string; items: Suggestion[]; }
interface SearchTurn { message: string; response: SearchResult | null; }
interface VoiceRecognition {
  lang: string;
  interimResults: boolean;
  onstart: (() => void) | null;
  onresult: ((event: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void) | null;
  onerror: ((event: { error: string }) => void) | null;
  onend: (() => void) | null;
  start(): void;
  abort(): void;
}
type VoiceConstructor = new () => VoiceRecognition;

@Component({
  imports: [CurrencyPipe, Icon, RouterLink, TranslatePipe, ListingSheet],
  changeDetection: ChangeDetectionStrategy.OnPush,
  templateUrl: './assistant.html',
  styleUrl: './assistant.css',
})
export class AssistantPage {
  private readonly http = inject(HttpClient);
  private readonly destroy = inject(DestroyRef);
  private readonly catalog = inject(CatalogService);
  protected readonly i18n = inject(I18nService);
  protected readonly message = signal('');
  protected readonly turns = signal<SearchTurn[]>([]);
  protected readonly busy = signal(false);
  protected readonly error = signal<'quota' | 'unavailable' | null>(null);
  protected readonly voiceAvailable = signal(false);
  protected readonly listening = signal(false);
  protected readonly microphoneReady = signal(false);
  protected readonly transcribing = signal(false);
  protected readonly voiceError = signal<string | null>(null);
  protected readonly selectedListing = signal<Listing | null>(null);
  protected readonly openingListing = signal<string | null>(null);
  protected readonly listingError = signal(false);
  private readonly chatScroll = viewChild<ElementRef<HTMLElement>>('chatScroll');
  private readonly composerInput = viewChild<ElementRef<HTMLTextAreaElement>>('composerInput');
  private searchRequest?: Subscription;
  private transcriptionRequest?: Subscription;
  private captureAttempt = 0;
  private preferNativeVoice = false;
  private scrollFrame = 0;
  private followConversation = true;
  private voiceConstructor?: VoiceConstructor;
  private recognition?: VoiceRecognition;
  private serverVoice = false;
  private recorder?: MediaRecorder;
  private stream?: MediaStream;
  private destroyed = false;
  private stopLevelMonitor?: () => void;
  private silenceTimer?: ReturnType<typeof setTimeout>;
  private voiceTimer?: ReturnType<typeof setTimeout>;

  private readonly auth = inject(AuthService);
  private readonly historyKey = () => 'ragab.assistant.history.' + (this.auth.user()?.userId ?? 'guest');
  protected readonly partialReply = signal<string | null>(null);
  private revealTimer?: ReturnType<typeof setInterval>;

  private async restoreHistory(): Promise<void> {
    try {
      if (localStorage.getItem('ragabpay.auth.session') && !this.auth.user()) await this.auth.ensureSession();
      if (this.destroyed || this.turns().length) return;
      const key = this.historyKey();
      const saved = JSON.parse(localStorage.getItem(key) ?? 'null');
      if (saved?.expires > Date.now() && Array.isArray(saved.turns)) {
        this.turns.set(saved.turns.filter((t: SearchTurn) => typeof t?.message === 'string' && Array.isArray(t.response?.items)).slice(-30));
        this.scrollToLatest();
      } else localStorage.removeItem(key);
    } catch { /* Storage can be unavailable in private browsing. */ }
  }

  private showReply(reply?: string): void {
    clearInterval(this.revealTimer);
    if (!reply || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let end = 0;
    this.partialReply.set('');
    this.revealTimer = setInterval(() => {
      end += Math.max(4, Math.ceil(reply.length / 18));
      this.partialReply.set(end >= reply.length ? null : reply.slice(0, end));
      if (end >= reply.length) clearInterval(this.revealTimer);
      this.scrollToLatest();
    }, 40);
  }

  constructor() {
    afterNextRender(() => {
      this.restoreViewportAfterKeyboard();
      void this.restoreHistory();
      const browser = window as Window & { SpeechRecognition?: VoiceConstructor; webkitSpeechRecognition?: VoiceConstructor };
      this.voiceConstructor = browser.SpeechRecognition ?? browser.webkitSpeechRecognition;
      this.voiceAvailable.set(!!this.voiceConstructor);
      if (typeof MediaRecorder !== 'undefined' && typeof navigator.mediaDevices?.getUserMedia === 'function') {
        this.http.get<{ voice: boolean }>('/api/v1/assistant/capabilities')
          .pipe(timeout(5000), takeUntilDestroyed(this.destroy)).subscribe({
            next: ({ voice }) => {
              this.serverVoice = voice;
              this.voiceAvailable.set(voice || !!this.voiceConstructor);
            },
            error: () => {},
          });
      }
    });
    this.destroy.onDestroy(() => {
      clearInterval(this.revealTimer);
      this.destroyed = true;
      if (this.scrollFrame) cancelAnimationFrame(this.scrollFrame);
      this.releaseCapture();
    });
  }

  protected conversationScrolled(): void {
    const panel = this.chatScroll()?.nativeElement;
    if (panel) this.followConversation = panel.scrollHeight - panel.scrollTop - panel.clientHeight < 35;
  }

  private restoreViewportAfterKeyboard(): void {
    const input = this.composerInput()?.nativeElement;
    const viewport = window.visualViewport;
    if (!input || !viewport || !matchMedia('(pointer: coarse)').matches) return;

    let timer: ReturnType<typeof setTimeout> | undefined;
    let settling = false;
    const restore = () => {
      if (document.activeElement !== input && viewport.scale === 1 && window.scrollY > 0) {
        window.scrollTo({ top: 0, behavior: 'instant' });
      }
    };
    const schedule = () => {
      if (!settling) return;
      clearTimeout(timer);
      timer = setTimeout(() => {
        restore();
        settling = false;
      }, 350);
    };
    const onBlur = () => {
      settling = true;
      schedule();
    };
    input.addEventListener('blur', onBlur);
    viewport.addEventListener('resize', schedule);
    viewport.addEventListener('scroll', schedule);
    this.destroy.onDestroy(() => {
      clearTimeout(timer);
      input.removeEventListener('blur', onBlur);
      viewport.removeEventListener('resize', schedule);
      viewport.removeEventListener('scroll', schedule);
    });
  }

  private scrollToLatest(): void {
    if (!this.followConversation || this.scrollFrame) return;
    this.scrollFrame = requestAnimationFrame(() => {
      this.scrollFrame = 0;
      const panel = this.chatScroll()?.nativeElement;
      if (panel && this.followConversation) panel.scrollTop = panel.scrollHeight;
    });
  }

  protected suggestChange(prompt: string): void {
    this.message.set(prompt);
    this.composerInput()?.nativeElement.focus({ preventScroll: true });
  }

  protected openStay(event: MouseEvent, item: Suggestion): void {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (this.openingListing()) return;
    this.listingError.set(false);
    this.openingListing.set(item.id);
    this.catalog.getById(item.id, this.i18n.language()).pipe(takeUntilDestroyed(this.destroy)).subscribe({
      next: listing => { this.selectedListing.set(listing); this.openingListing.set(null); },
      error: () => { this.listingError.set(true); this.openingListing.set(null); },
    });
  }

  protected search(event?: Event): void {
    event?.preventDefault();
    const message = this.message().trim();
    if (!message || this.busy() || this.listening() || this.transcribing()) return;
    this.followConversation = true;
    clearInterval(this.revealTimer);
    this.partialReply.set(null);
    const history = this.turns().filter(turn => turn.response).slice(-3).map(turn => turn.message);
    this.turns.update(turns => [...turns, { message, response: null }]);
    this.message.set('');
    this.error.set(null);
    this.busy.set(true);
    this.scrollToLatest();
    this.searchRequest = this.http.post<SearchResult>('/api/v1/assistant/search', { message, history, language: this.i18n.language() })
      .pipe(timeout(16000), takeUntilDestroyed(this.destroy)).subscribe({
        next: response => {
          this.turns.update(turns => [...turns.slice(0, -1), { message, response }]);
          try {
            localStorage.setItem(this.historyKey(), JSON.stringify({ expires: Date.now() + 3600000, turns: this.turns().slice(-30) }));
          } catch { /* Chat remains available when storage is full. */ }
          const count = response.items.length;
          const fallback = response.kind === 'dates' ? 'assistant.askDates'
            : response.kind === 'chat' || response.kind === 'clarify' ? 'assistant.askDetails'
            : count === 0 ? 'assistant.noMatchesReply' : count === 1 ? 'assistant.oneMatch' : 'assistant.matchReply';
          this.showReply(response.reply || this.i18n.text(fallback).replace('{count}', String(count)));
          this.busy.set(false);
          this.scrollToLatest();
        },
        error: (error: unknown) => {
          this.error.set(error instanceof HttpErrorResponse && error.status === 429 ? 'quota' : 'unavailable');
          this.turns.update(turns => turns.slice(0, -1));
          if (!this.message()) this.message.set(message);
          this.busy.set(false);
          this.scrollToLatest();
        },
      });
  }

  protected cancelSearch(): void {
    if (!this.busy()) return;
    this.searchRequest?.unsubscribe();
    const pending = this.turns().at(-1);
    if (pending && !pending.response && !this.message()) this.message.set(pending.message);
    this.turns.update(turns => turns.slice(0, -1));
    this.busy.set(false);
    this.scrollToLatest();
  }

  protected toggleVoice(): void {
    if (this.transcribing()) {
      this.transcriptionRequest?.unsubscribe();
      this.releaseCapture();
      this.transcribing.set(false);
      return;
    }
    if (this.listening()) {
      if (this.recorder) this.finishRecording(this.recorder);
      else this.releaseCapture();
      return;
    }
    if (this.busy()) return;
    this.voiceError.set(null);
    if (this.serverVoice && (!this.preferNativeVoice || !this.voiceConstructor)) {
      void this.recordVoice();
      return;
    }
    if (!this.voiceConstructor) return;
    const recognition = new this.voiceConstructor();
    this.recognition = recognition;
    recognition.lang = this.i18n.language() === 'ar' ? 'ar-EG' : 'en';
    recognition.interimResults = true;
    let heardSpeech = false;
    const finish = () => {
      if (this.recognition !== recognition) return;
      clearTimeout(this.voiceTimer);
      this.recognition = undefined;
      this.listening.set(false);
      this.microphoneReady.set(false);
    };
    recognition.onstart = () => this.microphoneReady.set(true);
    recognition.onresult = event => {
      if (this.recognition !== recognition || this.destroyed) return;
      const transcript = Array.from(event.results, result => result[0]?.transcript ?? '').join(' ').trim();
      if (!transcript) return;
      heardSpeech = true;
      this.message.set(transcript.slice(0, 400));
      clearTimeout(this.silenceTimer);
      this.silenceTimer = setTimeout(() => {
        if (this.recognition !== recognition) return;
        this.releaseCapture();
        this.search();
      }, 2000);
    };
    recognition.onerror = event => {
      if (this.recognition !== recognition || this.destroyed) return;
      this.preferNativeVoice = false;
      if (event.error !== 'aborted' && !heardSpeech) {
        this.voiceError.set(event.error === 'not-allowed' || event.error === 'service-not-allowed'
          ? 'assistant.voicePermission'
          : event.error === 'no-speech' ? 'assistant.voiceNoSpeech' : 'assistant.voiceError');
      }
      finish();
    };
    recognition.onend = () => {
      if (this.recognition !== recognition) return;
      finish();
      clearTimeout(this.silenceTimer);
      if (heardSpeech && !this.voiceError()) this.search();
      if (!heardSpeech && !this.voiceError()) this.voiceError.set('assistant.voiceNoSpeech');
    };
    try {
      recognition.start();
      this.listening.set(true);
      this.voiceTimer = setTimeout(() => {
        finish();
        recognition.abort();
        if (!heardSpeech) this.voiceError.set('assistant.voiceNoSpeech');
      }, 20_000);
    } catch {
      this.recognition = undefined;
      this.voiceError.set('assistant.voiceError');
    }
  }

  private monitorSilence(stream: MediaStream, recorder: MediaRecorder): void {
    const context = new AudioContext();
    const source = context.createMediaStreamSource(stream);
    const analyser = context.createAnalyser();
    analyser.fftSize = 1024;
    source.connect(analyser);
    const samples = new Float32Array(analyser.fftSize);
    let lastSpeech = 0;
    let voicedFrames = 0;
    const timer = setInterval(() => {
      if (context.state !== 'running') return;
      analyser.getFloatTimeDomainData(samples);
      let power = 0;
      for (const sample of samples) power += sample * sample;
      if (Math.sqrt(power / samples.length) > 0.012) {
        voicedFrames++;
        lastSpeech = performance.now();
      } else if (voicedFrames >= 2 && performance.now() - lastSpeech >= 2000) {
        this.finishRecording(recorder);
      }
    }, 100);
    this.stopLevelMonitor = () => {
      clearInterval(timer);
      source.disconnect();
      analyser.disconnect();
      void context.close().catch(() => {});
      this.stopLevelMonitor = undefined;
    };
    void context.resume().catch(() => {});
  }

  private releaseCapture(): void {
    this.stopLevelMonitor?.();
    clearTimeout(this.silenceTimer);
    this.captureAttempt++;
    clearTimeout(this.voiceTimer);
    const recognition = this.recognition;
    this.recognition = undefined;
    recognition?.abort();
    if (this.recorder) {
      this.recorder.onstop = null;
      this.recorder.onerror = null;
      this.recorder.ondataavailable = null;
    }
    this.recorder = undefined;
    this.stream?.getTracks().forEach(track => track.stop());
    this.stream = undefined;
    this.listening.set(false);
    this.microphoneReady.set(false);
  }

  private finishRecording(recorder: MediaRecorder): void {
    if (this.recorder !== recorder) return;
    this.stopLevelMonitor?.();
    clearTimeout(this.voiceTimer);
    this.listening.set(false);
    this.microphoneReady.set(false);
    this.transcribing.set(true);
    this.voiceTimer = setTimeout(() => {
      this.releaseCapture();
      this.transcribing.set(false);
      this.voiceError.set('assistant.voiceError');
    }, 1500);
    try {
      if (recorder.state !== 'inactive') recorder.stop();
    } catch {
      this.releaseCapture();
      this.transcribing.set(false);
      this.voiceError.set('assistant.voiceError');
    }
  }

  private async recordVoice(): Promise<void> {
    const attempt = ++this.captureAttempt;
    this.voiceTimer = setTimeout(() => {
      this.captureAttempt++;
      this.listening.set(false);
      this.voiceError.set('assistant.voiceError');
    }, 10_000);
    this.listening.set(true);
    this.microphoneReady.set(false);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1 } });
      if (this.destroyed || attempt !== this.captureAttempt) {
        stream.getTracks().forEach(track => track.stop());
        return;
      }
      clearTimeout(this.voiceTimer);

      this.stream = stream;
      const mimeType = ['audio/webm;codecs=opus', 'audio/mp4', 'audio/webm', 'audio/ogg']
        .find(type => MediaRecorder.isTypeSupported(type));
      const recorder = new MediaRecorder(stream, { ...(mimeType ? { mimeType } : {}), audioBitsPerSecond: 64_000 });
      this.recorder = recorder;
      const chunks: Blob[] = [];
      recorder.ondataavailable = event => { if (event.data.size) chunks.push(event.data); };
      recorder.onerror = () => {
        if (this.recorder !== recorder) return;
        this.releaseCapture();
        this.transcribing.set(false);
        this.voiceError.set('assistant.voiceError');
      };
      recorder.onstop = () => {
        if (this.recorder !== recorder) return;
        const audio = new Blob(chunks, { type: recorder.mimeType || mimeType });
        this.releaseCapture();
        if (!audio.size) {
          this.transcribing.set(false);
          this.voiceError.set('assistant.voiceNoSpeech');
          return;
        }
        this.transcribe(audio);
      };
      recorder.start();
      try { this.monitorSilence(stream, recorder); } catch { /* Manual stop remains available. */ }
      this.microphoneReady.set(true);
      this.voiceTimer = setTimeout(() => this.finishRecording(recorder), 12_000);
    } catch (error) {
      if (this.destroyed || attempt !== this.captureAttempt) return;
      this.releaseCapture();
      this.voiceError.set(error instanceof DOMException && error.name === 'NotAllowedError'
        ? 'assistant.voicePermission' : 'assistant.voiceError');
    }
  }

  private transcribe(audio: Blob): void {
    const form = new FormData();
    form.append('audio', audio, 'voice');
    form.append('language', this.i18n.language());
    this.transcribing.set(true);
    this.transcriptionRequest = this.http.post<{ text: string }>('/api/v1/assistant/transcribe', form)
      .pipe(timeout(13000), takeUntilDestroyed(this.destroy)).subscribe({
        next: ({ text }) => {
          this.transcribing.set(false);
          if (text.trim()) {
            this.message.update(current => [current.trim(), text.trim()].filter(Boolean).join(' ').slice(0, 400));
            this.search();
          }
          else this.voiceError.set('assistant.voiceNoSpeech');
        },
        error: () => {
          this.transcribing.set(false);
          this.preferNativeVoice = true;
          this.voiceError.set('assistant.voiceError');
        },
      });
  }


}
