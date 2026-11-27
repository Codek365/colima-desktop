/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        orb: {
          sidebar: '#0E111A',
          list: '#121622',
          canvas: '#0F131E',
          card: '#181E2E',
          elevated: '#1F273B'
        }
      }
    }
  },
  plugins: []
};
