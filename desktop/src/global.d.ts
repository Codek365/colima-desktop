import type { colimaAPI } from '../electron/preload';

declare global {
  interface Window {
    colimaAPI: typeof colimaAPI;
  }
}

export {};
