import { onBeforeUnmount, ref } from 'vue'

export type FrameState = 'idle' | 'loading' | 'ready' | 'slow'

/** Event the Flutter app sends on its window once it has drawn. */
const FIRST_FRAME = 'flutter-first-frame'

/** After this long without a first frame we offer a way out. */
export const SLOW_AFTER_MS = 30_000

/** Focuses the app in [frame] and calls [ready] once it has drawn. */
function watchFirstFrame(frame: HTMLIFrameElement, ready: () => void) {
  frame.contentWindow?.addEventListener(FIRST_FRAME, ready, { once: true })
  frame.focus()
}

/** Follows the playable app in an iframe from click to first frame. */
export function useAppFrame() {
  const state = ref<FrameState>('idle')
  let timer: ReturnType<typeof setTimeout> | undefined

  function start() {
    state.value = 'loading'
    timer = setTimeout(() => (state.value = 'slow'), SLOW_AFTER_MS)
  }

  function ready() {
    clearTimeout(timer)
    state.value = 'ready'
  }

  onBeforeUnmount(() => clearTimeout(timer))
  const onFrameLoad = (event: Event) => watchFirstFrame(event.target as HTMLIFrameElement, ready)
  return { state, start, onFrameLoad }
}
