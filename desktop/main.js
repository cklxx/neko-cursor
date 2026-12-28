/**
 * NekoCursor — Cross-platform Desktop Overlay (Windows / Linux X11 / macOS)
 * Shares the exact same clean-room 2.5D procedural rig in ../web/js/
 */
const path = require("path");
const { app, BrowserWindow, Tray, Menu, screen, nativeImage, dialog } = require("electron");

let win = null;
let tray = null;
let paused = false;
let currentPet = "black";
let currentScale = 1.0;
let soundOn = true;

const PETS = [
  ["black", "黑猫 (Black Cat)"],
  ["orange", "橘猫 (Orange Tabby)"],
  ["tuxedo", "奶牛猫 (Tuxedo Cat)"],
  ["calico", "三花猫 (Calico Cat)"],
  ["snow", "白猫 (Snow Cat)"],
  ["siamese", "暹罗猫 (Siamese)"],
  ["shiba", "柴犬 (Shiba Inu)"],
  ["hamster", "仓鼠 (Hamster)"],
  ["bunny", "小兔 (Bunny)"],
];

function createOverlay() {
  const dim = 240;
  win = new BrowserWindow({
    width: dim,
    height: dim,
    transparent: true,
    frame: false,
    alwaysOnTop: true,
    skipTaskbar: true,
    resizable: false,
    hasShadow: false,
    focusable: false,
    webPreferences: {
      nodeIntegration: true,
      contextIsolation: false,
    },
  });

  win.setIgnoreMouseEvents(true, { forward: true });
  win.setAlwaysOnTop(true, "screen-saver");
  win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  win.loadFile(path.join(__dirname, "overlay.html"));

  // Poll global cursor position at 60Hz (works cross-platform with zero extra native addons)
  setInterval(() => {
    if (paused || !win || win.isDestroyed()) return;
    const pt = screen.getCursorScreenPoint();
    const ox = pt.x + Math.round(28 * currentScale);
    const oy = pt.y + Math.round(24 * currentScale);
    win.setPosition(ox - Math.round(dim / 2), oy - Math.round(dim * 0.68), false);
    win.webContents.send("cursor", { x: pt.x, y: pt.y });
  }, 16);
}

function buildTrayMenu() {
  const menu = Menu.buildFromTemplate([
    { label: "NekoCursor · 桌面猫猫", enabled: false },
    { type: "separator" },
    {
      label: paused ? "恢复显示 (Resume)" : "暂停隐藏 (Pause)",
      click: () => {
        paused = !paused;
        if (paused) win.hide();
        else win.showInactive();
        buildTrayMenu();
      },
    },
    {
      label: "选择宠物",
      submenu: PETS.map(([id, label]) => ({
        label,
        type: "radio",
        checked: currentPet === id,
        click: () => {
          currentPet = id;
          win.webContents.send("config", { petId: id, trigger: "meow" });
          buildTrayMenu();
        },
      })),
    },
    {
      label: "大小 (Size)",
      submenu: [
        ["小号 (0.65x)", 0.65],
        ["标准 (1.0x)", 1.0],
        ["大号 (1.35x)", 1.35],
      ].map(([label, val]) => ({
        label,
        type: "radio",
        checked: Math.abs(currentScale - val) < 0.05,
        click: () => {
          currentScale = val;
          win.webContents.send("config", { scale: val });
          buildTrayMenu();
        },
      })),
    },
    {
      label: "音效 (Sound)",
      type: "checkbox",
      checked: soundOn,
      click: () => {
        soundOn = !soundOn;
        win.webContents.send("config", { sound: soundOn });
      },
    },
    {
      label: "自定义头像...",
      click: async () => {
        const res = await dialog.showOpenDialog({
          properties: ["openFile"],
          filters: [{ name: "Images", extensions: ["png", "jpg", "jpeg", "webp", "gif"] }],
        });
        if (!res.canceled && res.filePaths[0]) {
          win.webContents.send("config", { avatarPath: res.filePaths[0], trigger: "meow" });
        }
      },
    },
    {
      label: "动作演示",
      submenu: [
        ["喵喵叫", "meow"],
        ["拍拍爪", "paw_left"],
        ["翻滚", "roll"],
        ["呼噜蹭", "purr"],
        ["转晕倒", "dizzy"],
        ["伸懒腰", "stretch"],
        ["打个盹", "sleep"],
      ].map(([label, clip]) => ({
        label,
        click: () => win.webContents.send("config", { trigger: clip }),
      })),
    },
    { type: "separator" },
    { label: "退出 (Quit)", click: () => app.quit() },
  ]);
  tray.setContextMenu(menu);
}

app.whenReady().then(() => {
  createOverlay();
  // Minimal inline 16x16 PNG tray icon fallback
  const iconSvg =
    "data:image/svg+xml;base64," +
    Buffer.from(
      `<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 64 64"><path d="M12 8 L24 22 Q32 20 40 22 L52 8 L54 36 Q54 54 32 54 Q10 54 10 36 Z" fill="#0B0B0E"/><circle cx="24" cy="36" r="5" fill="#F0B93A"/><circle cx="40" cy="36" r="5" fill="#F0B93A"/></svg>`
    ).toString("base64");
  tray = new Tray(nativeImage.createFromDataURL(iconSvg));
  tray.setToolTip("NekoCursor");
  buildTrayMenu();
});
