'use strict';
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('api', {
  onState: (cb) => ipcRenderer.on('state', (_e, s) => cb(s)),
  getState: () => ipcRenderer.invoke('get-state'),
  send: (text) => ipcRenderer.send('send', text),
  stop: () => ipcRenderer.send('stop'),
  dismiss: () => ipcRenderer.send('dismiss'),
  newChat: () => ipcRenderer.send('new-chat'),
  openChat: () => ipcRenderer.send('open-chat'),
  resize: (h) => ipcRenderer.send('island-resize', h),
});
