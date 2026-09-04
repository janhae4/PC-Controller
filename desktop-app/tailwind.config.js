/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      colors: {
        background: '#09090b',
        card: '#18181b',
        border: '#27272a',
        neon: {
          cyan: '#38bdf8',
          emerald: '#10b981',
          crimson: '#f43f5e',
          amber: '#f59e0b',
        },
      },
    },
  },
  plugins: [],
}
