import { cloudflare } from '@cloudflare/vite-plugin'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  // The showcase is a GitHub Pages user site served from the root, so the
  // published build uses VITE_BASE=/. VITE_BASE still allows a subpath host.
  base: process.env.VITE_BASE || '/',
  plugins: [react(), tailwindcss(), cloudflare()],
  server: { port: 5366, strictPort: false },
})
