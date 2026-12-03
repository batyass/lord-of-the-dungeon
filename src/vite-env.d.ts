/// <reference types="vite/client" />

interface ImportMetaEnv {
  /** Absolute URL of the hosted Godot Web build (index.html). Empty in local dev. */
  readonly VITE_GAME_URL?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
