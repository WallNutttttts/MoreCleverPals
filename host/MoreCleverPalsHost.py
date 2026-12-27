"""MoreCleverPals · Windows co-op host. Never starts sharing on launch."""
import ctypes
from pathlib import Path
import queue
import secrets
import sys
import threading
import tkinter as tk
from tkinter import filedialog, messagebox, ttk
import webbrowser

import share
import windows_store as store

GUIDE = "https://github.com/" + share.REPO + "#readme"
MESSAGES = {
    "saved": ("已保存到 settings.ini，下次打开将自动读取。", "Saved to settings.ini. It will load on the next launch."),
    "cli": ("请使用仓库所有者的账号登录 GitHub CLI。", "Sign in to GitHub CLI as the repository owner."),
    "cli_room": ("使用本机登录时请填写 用户名/pal-room。", "For CLI mode, use owner/pal-room."),
    "restart": ("等待游戏加载邀请码模块。请保持工具运行并重启游戏。", "Waiting for the invite module. Restart the game with the helper open."),
    "changed": ("远程房间状态已被其他会话更新。当前发布已停止。", "Another session updated the room. Publishing stopped."),
    "other": ("另一实例正在分享。请先停止该实例。", "Another helper is sharing. Stop it first."),
    "idle": ("分享已关闭。访客通过房间链接和口令获取邀请码。", "Sharing is off. Guests need the room link and passphrase."),
    "connecting": ("正在检查数据仓库…", "Checking the data repository…"),
    "waiting": ("已连接，等待合作房间。请确认游戏内已允许读取邀请码。", "Waiting for a co-op world. Check invite access in game."),
    "published": ("上次加密上传时间  {}  ·  更新间隔 {} 分钟", "Last encrypted upload at {}  ·  Interval {} min"),
    "stopping": ("正在停止分享…", "Stopping sharing…"),
    "expires": ("未能通知下线。网页会在上次更新过期后隐藏邀请码。", "Offline update failed. The page will hide the code at expiry."),
    "retry": ("暂时无法同步，将自动重试。", "Sync paused. Retrying automatically."),
    "room": ("请按「用户名/仓库名」格式填写独立数据仓库。", "Use owner/repository for a separate data repository."),
    "public": ("请使用自己的公开数据仓库。", "Choose your own public data repository."),
    "file": ("已有同名文件且格式不同，未覆盖。", "An unrelated mcp-room.json exists. No changes made."),
    "token": ("请填写 GitHub 精细粒度个人令牌。", "Enter a fine-grained GitHub personal access token."),
    "password": ("请输入 6 位数字口令，允许重复数字和前导零。", "Enter six digits. Leading zeros and repeated digits are fine."),
    "folder": ("请选择运行过本模组的 UE4SS/Mods/shared 目录。", "Select UE4SS/Mods/shared after running the mod at least once."),
    "disk": ("无法读写本机文件，请检查目录和权限。", "Cannot read or write local files. Check the folder and permissions."),
    "forgot": ("已清除本机保存的设置。", "Saved settings cleared."),
    "401": ("令牌无效或已到期。", "The token is invalid or expired."),
    "403": ("无写入权限或访问受限。请检查令牌的 Contents 权限。", "Access denied or limited. Check Contents write permission."),
    "404": ("请检查仓库名称和令牌选定的仓库。", "Check the repository name and the token’s repository selection."),
    "422": ("写入失败。请初始化 README 并检查分支保护。", "Write rejected. Initialize the README and check branch protection."),
    "redirect": ("拒绝重定向。请核对仓库名称。", "Redirect refused. Check the repository name."),
    "error": ("分享已停止。请检查设置和网络。", "Sharing stopped. Check the settings and connection."),
}


def worker(events, stop, args):
    try:
        request = args[0] / share.REQUEST
        if request.exists():
            import time
            if abs(time.time() - request.stat().st_mtime) < 15:
                raise share.Problem("other")
        while not store.initialize_game(args[0]):
            events.put(("restart",))
            if stop.wait(2):
                return
        share.run(*args, stop, lambda *msg: events.put(msg))
    except share.Problem as exc:
        events.put((str(exc),))
    except (OSError, ValueError):
        events.put(("disk",))
    except Exception:
        events.put(("error",))
    finally:
        events.put(("done",))


class Window:
    def __init__(self, root):
        self.root = root
        self.en = ctypes.windll.kernel32.GetUserDefaultUILanguage() & 1023 != 4
        self.events = queue.Queue()
        self.stop = None
        self.closing = False
        self.status = ("idle",)
        self.values = [tk.StringVar(value=x) for x in (store.locate(), "", "", share.new_pin())]
        self.remember = tk.BooleanVar(value=True)
        if store.SAVED.exists() or store.LEGACY.exists():
            try:
                for var, value in zip(self.values, store.load()):
                    var.set(value)
                self.remember.set(True)
            except Exception:
                self.status = ("disk",)
        root.title("MoreCleverPals   /   0.0.6   ·   settings.ini")
        root.configure(bg="#f4f8f7")
        root.resizable(True, False)
        root.columnconfigure(0, weight=1)
        root.protocol("WM_DELETE_WINDOW", self.close)
        root.report_callback_exception = lambda *_: self.show("error")
        self.values[1].trace_add("write", self.update_link)
        self.link = tk.StringVar()
        self.draw()
        self.poll()

    def t(self, zh, en):
        return en if self.en else zh

    def draw(self):
        root = self.root
        for widget in root.winfo_children():
            widget.destroy()
        t = self.t
        font = "Segoe UI" if self.en else "Microsoft YaHei UI"
        root.option_add("*Font", (font, 10))
        ttk.Style().configure("TButton", font=(font, 10), padding=(8, 5))
        body = tk.Frame(root, bg="#f4f8f7", padx=24, pady=16)
        body.grid(sticky="ew")
        body.columnconfigure(0, weight=1)
        self.edits = []

        def label(text, row):
            tk.Label(body, text=text, fg="#294c54", bg="#f4f8f7", font=(font, 10, "bold")).grid(
                row=row, column=0, columnspan=4, sticky="w", pady=(10, 2))

        def button(text, command, row, col, edit=False):
            b = ttk.Button(body, text=text, command=command)
            b.grid(row=row, column=col, padx=(7, 0), sticky="ew")
            if edit:
                self.edits.append(b)
            return b

        tk.Label(body, text=t("合作房间", "Co-op room"), font=(font, 19, "bold"),
                 bg="#f4f8f7", fg="#103c43").grid(row=0, column=0, sticky="w")
        button(t("配置指南", "Setup guide"), lambda: webbrowser.open(GUIDE), 0, 2)
        button(t("English", "简体中文"), self.translate, 0, 3)
        cli = self.values[2].get() == share.CLI
        captions = (t("游戏目录  ·  UE4SS / Mods / shared", "Game folder  ·  UE4SS / Mods / shared"),
                    t("公开数据仓库  ·  用户名/仓库名", "Public data repository  ·  owner/repository"),
                    t("GitHub 授权  ·  使用本机登录，无需填写令牌", "GitHub CLI  ·  Using the local sign-in") if cli else t("GitHub 令牌  ·  仅授权数据仓库读写 Contents", "GitHub token  ·  Contents read/write on that repository only"),
                    t("房间口令  ·  6 位数字，允许重复数字和前导零", "Room PIN  ·  Any 6 digits, including leading zeros"))
        self.entries = []
        for i, (var, caption) in enumerate(zip(self.values, captions)):
            label(caption, 1 + 2*i)
            field = ttk.Entry(body, font=(font, 10), textvariable=var, width=44, show="*" if i == 3 or (i == 2 and not cli) else "")
            field.grid(row=2 + 2*i, column=0, columnspan=2 if i == 3 else 3, sticky="nsew", ipady=4)
            self.edits.append(field)
            self.entries.append(field)
        button(t("浏览", "Browse"), self.browse, 2, 3, True)
        button(t("新建仓库", "New repo"), lambda: webbrowser.open("https://github.com/new?name=pal-room"), 4, 3, True)
        button(t("改用令牌", "Use token") if cli else t("本机登录", "Use CLI"), self.switch_auth, 6, 3, True)
        button(t("重新生成", "Regenerate"), self.generate, 8, 2, True)
        button(t("查看口令", "View PIN"), self.peek, 8, 3)
        rem = tk.Checkbutton(body, variable=self.remember, bg="#f4f8f7", fg="#294c54", anchor="w",
                              text=t("自动保存设置（凭据由 Windows 加密）", "Save to settings.ini (Windows encryption)"))
        rem.grid(row=9, column=0, columnspan=2, sticky="w", pady=(10, 0))
        self.edits.append(rem)
        button(t("保存配置", "Save"), self.save_only, 9, 2, True)
        button(t("清除保存", "Forget"), self.forget, 9, 3, True)
        label(t("访客链接  ·  不含口令", "Guest link  ·  No passphrase included"), 10)
        ttk.Entry(body, textvariable=self.link, state="readonly", font=(font, 10)).grid(
            row=11, column=0, columnspan=3, sticky="nsew", ipady=4)
        self.copybtn = button(t("复制链接", "Copy link"), self.copy, 11, 3)
        self.update_link()
        tk.Label(body, text=t("分享期间请保持工具运行。公开仓库会保留加密记录及更新时间。",
                              "Leave this open while hosting. Encrypted history and timestamps are public."),
                 bg="#f4f8f7", fg="#476771", font=(font, 9)).grid(row=12, column=0, columnspan=4, sticky="w", pady=(14, 8))
        self.state = tk.Label(body, anchor="w", padx=10, pady=10, bg="#e1efed", fg="#185954", font=(font, 10))
        self.state.grid(row=13, column=0, columnspan=4, sticky="ew")
        self.action = tk.Button(body, relief="flat", fg="white", bg="#066f68", activebackground="#005955",
                                activeforeground="white", font=(font, 11, "bold"), command=self.toggle, pady=8)
        self.action.grid(row=14, column=0, columnspan=4, sticky="ew", pady=(14, 0))
        self.refresh()
        root.update_idletasks()
        root.minsize(body.winfo_reqwidth(), body.winfo_reqheight())

    def translate(self):
        self.en = not self.en
        self.draw()

    def switch_auth(self):
        if self.values[2].get() not in ("", share.CLI):
            if not messagebox.askyesno("MoreCleverPals", self.t("切换后会清空令牌输入框，继续吗？",
                                                            "Switch methods and clear the token field?")):
                return
        self.values[2].set("" if self.values[2].get() == share.CLI else share.CLI)
        self.draw()

    def generate(self):
        if messagebox.askyesno("MoreCleverPals", self.t("确认重新生成 6 位数字口令？访客需使用新口令。",
                                                     "Generate a new 6-digit PIN? Friends will need it.")):
            self.values[3].set(share.new_pin())

    def peek(self):
        field = self.entries[3]
        field.configure(show="" if field.cget("show") else "*")
        self.root.after(15000, lambda: field.winfo_exists() and field.configure(show="*"))

    def update_link(self, *_):
        try:
            self.link.set(share.PAGES + "#" + share.check_room(self.values[1].get().strip()))
        except share.Problem:
            self.link.set("")

    def copy(self):
        if not self.link.get():
            return self.show("room")
        self.root.clipboard_clear()
        self.root.clipboard_append(self.link.get())
        self.copybtn.configure(text=self.t("已复制", "Copied"))
        self.root.after(1800, lambda: self.copybtn.configure(text=self.t("复制链接", "Copy link")))

    def browse(self):
        folder = filedialog.askdirectory(initialdir=self.values[0].get() or None)
        if folder:
            self.values[0].set(folder)

    def forget(self):
        if not messagebox.askyesno("MoreCleverPals", self.t("清除本机保存的设置和口令？", "Clear saved settings and passphrase?")):
            return
        try:
            store.SAVED.unlink(missing_ok=True)
            store.LEGACY.unlink(missing_ok=True)
            self.remember.set(False)
            self.values[2].set("")
            self.values[3].set(share.new_pin())
            self.show("forgot")
            self.draw()
        except OSError:
            self.show("disk")

    def show(self, *status):
        self.status = status
        name, *args = status
        self.state.configure(text=self.t(*MESSAGES.get(name, MESSAGES["error"])).format(*args))

    def refresh(self):
        active = self.stop is not None
        self.action.configure(text=self.t("停止分享", "Stop sharing") if active else self.t("开始分享", "Start sharing"),
                              state="disabled" if active and self.stop.is_set() else "normal")
        for field in self.edits:
            field.configure(state="disabled" if active else "normal")
        if self.values[2].get() == share.CLI:
            self.entries[2].configure(state="readonly")
        if active:
            self.entries[3].configure(state="readonly")
        self.show(*self.status)

    def save_only(self):
        if self.collect(True):
            self.remember.set(True)
            self.show("saved")

    def collect(self, persist):
        folder, room, token, password = [v.get() for v in self.values]
        folder = Path(folder.strip()).resolve()
        room, token = room.strip(), token.strip()
        if folder.name.lower() != "shared" or not (folder / "MoreCleverPals.ini").is_file():
            return self.show("folder")
        try:
            share.validate(room, token, password)
            if persist:
                store.save(folder, room, token, password)
            return folder, room, token, password
        except share.Problem as exc:
            self.show(str(exc))
        except Exception:
            self.show("disk")

    def toggle(self):
        if self.stop:
            self.stop.set()
            self.show("stopping")
            self.refresh()
            return
        args = self.collect(self.remember.get())
        if not args:
            return
        folder, room, token, password = args
        self.entries[3].configure(show="*")
        self.stop = threading.Event()
        self.show("connecting")
        self.refresh()
        threading.Thread(target=worker, args=(self.events, self.stop, (folder, room, token, password))).start()

    def poll(self):
        while not self.events.empty():
            event = self.events.get()
            if event[0] == "done":
                self.stop = None
                if self.closing:
                    self.root.destroy()
                    return
                if self.status[0] in ("waiting", "connecting", "published", "stopping", "retry", "restart"):
                    self.show("idle")
                self.refresh()
            else:
                self.show(*event)
        self.root.after(150, self.poll)

    def close(self):
        if self.stop:
            self.closing = True
            self.toggle()
        else:
            self.root.destroy()


def main():
    ctypes.windll.user32.SetProcessDPIAware()
    if sys.argv[1:] == ["--self-test"]:
        try:
            root = tk.Tk()
            root.withdraw()
            store.SAVED = Path(__file__).with_name("unused-test-store")
            store.LEGACY = store.SAVED
            window = Window(root)
            window.translate()
            root.destroy()
            sample = secrets.token_bytes(16)
            if store.protect(store.protect(sample), True) != sample:
                return 1
            packet = share.seal(share.new_pin(), share.Signal("DEMO-ONLY", 3), 1700000000)
            return 0 if share.valid_packet(packet) else 1
        except Exception:
            return 1
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateMutexW.restype = ctypes.c_void_p
    handle = kernel.CreateMutexW(None, False, "Local\\MoreCleverPalsHost.SettingsIni")
    if not handle or ctypes.get_last_error() == 183:
        messagebox.showinfo("MoreCleverPals", "分享工具已运行或不可用。\nHost already running or unavailable.")
        return
    root = tk.Tk()
    icon = Path(__file__).with_name("thumbnail.png")
    if icon.is_file():
        root.iconphoto(True, tk.PhotoImage(file=str(icon)).subsample(8))
    Window(root)
    root.mainloop()


if __name__ == "__main__":
    sys.exit(main())
