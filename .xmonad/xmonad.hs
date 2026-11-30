import qualified Data.Map as M
import Data.Monoid
import Graphics.X11.ExtraTypes.XF86
import System.Exit
import XMonad
import XMonad.Actions.CycleWS
import XMonad.Actions.Navigation2D (Direction2D (..), Navigation2DConfig (..), centerNavigation, hybridOf, sideNavigation, windowGo, withNavigation2DConfig)
import XMonad.Hooks.StatusBar (statusBarProp, withSB)
import XMonad.Hooks.StatusBar.PP (PP (..), wrap, xmobarColor, xmobarPP)
import XMonad.Hooks.EwmhDesktops
import XMonad.Hooks.ManageDocks (docks, avoidStruts, manageDocks)
import XMonad.Hooks.ManageHelpers (doCenterFloat, doFullFloat, doRectFloat, isDialog, isFullscreen)

import XMonad.Layout.GridVariants (Grid (Grid))
import XMonad.Layout.LayoutModifier
import XMonad.Layout.MultiToggle (mkToggle, single)
import qualified XMonad.Layout.MultiToggle as MT (Toggle (..))
import XMonad.Layout.MultiToggle.Instances (StdTransformers (NBFULL))
import XMonad.Layout.NoBorders
import XMonad.Layout.Renamed
import XMonad.Layout.ResizableTile
import XMonad.Layout.Simplest
import XMonad.Layout.Spacing
import XMonad.Layout.SubLayouts
import XMonad.Layout.Tabbed
import XMonad.Layout.ThreeColumns
import XMonad.Layout.WindowNavigation

import qualified XMonad.StackSet as W
import XMonad.Util.EZConfig (additionalKeys)
import XMonad.Util.SpawnOnce
import System.Posix.Env (setEnv)

myFont :: String
myFont = "xft:JetBrains Mono Nerd Font:regular:size=14:antialias=true:hinting=true"

myTerminal :: [Char]
myTerminal = "alacritty"

myFocusFollowsMouse :: Bool
myFocusFollowsMouse = True

myClickJustFocuses :: Bool
myClickJustFocuses = False

myBorderWidth :: Dimension
myBorderWidth = 3

myModMask :: KeyMask
myModMask = mod4Mask

-- Named workspaces, so manageHook shifts reference them by name rather than by
-- a fragile list index (reordering myWorkspaces can't silently misroute apps).
wsEmacs, wsTerm, wsAI, wsSSH, wsZoom, wsChat :: String
wsEmacs = "<icon=Emacs.xpm/>"
wsTerm = "<icon=Terminal.xpm/>"
wsAI = "<fn=2><fc=white>\xf085</fc></fn>"
wsSSH = "<fn=2><fc=white>\xf233</fc></fn>"
wsZoom = "5"
wsChat = "<icon=Chat.xpm/>"

myWorkspaces :: [String]
myWorkspaces =
  [ wsEmacs,
    wsTerm,
    wsAI,
    wsSSH,
    wsZoom,
    "6",
    "7",
    "8",
    wsChat
  ]
    ++ (map snd myExtraWorkspaces)

myExtraWorkspaces = [(xK_0, "<icon=Chrome.xpm/>")]

myNormalBorderColor = "#2e3440"

-- myFocusedBorderColor = "#ff0000"
myFocusedBorderColor = "#33a38f"

myAdditionalKeys =
  [ ((myModMask, key), (windows $ W.greedyView ws))
    | (key, ws) <- myExtraWorkspaces
  ]
    ++ [ ((myModMask .|. shiftMask, key), (windows $ W.shift ws))
         | (key, ws) <- myExtraWorkspaces
       ]

-- Directional-focus strategy for tiled windows. The Navigation2D default
-- (hybridOf lineNavigation sideNavigation) shoots a ray from the centre of the
-- focused window; with Spacing, that ray can pass straight through the gap
-- between two stacked neighbours (e.g. a side column split at the exact height
-- of a tall master's centre) and, because we wrap, hit a wrapped copy of a
-- window on the far side instead. lineNavigation then "succeeds", so the
-- fallback never runs and the stacked neighbours are unreachable.
-- sideNavigation pushes the whole edge instead of a single ray, so any
-- window that overlaps the focused one is a candidate.
myNav2DConfig :: Navigation2DConfig
myNav2DConfig = def { defaultTiledNavigation = hybridOf sideNavigation centerNavigation }

-- Layout-aware focus: geometric (wrapping) nav in tiled layouts, but in the
-- "full" layout (all windows stacked at full screen) there are no spatial
-- neighbours, so fall back to linear stack cycling.
focusDir :: Direction2D -> X ()
focusDir dir = do
  l <- gets (description . W.layout . W.workspace . W.current . windowset)
  if l `elem` ["full", "Full"]
    then windows (if dir == D || dir == R then W.focusDown else W.focusUp)
    else windowGo dir True

myKeys conf@(XConfig {XMonad.modMask = modm}) =
  M.fromList $
    -- launch a terminal
    [ ((modm .|. shiftMask, xK_Return), spawn $ XMonad.terminal conf),
      -- launch dmenu
      ((modm, xK_x), spawn "~/.config/rofi/run.sh"),
      ((modm, xK_p), spawn "rofi -show drun"),
      -- launch gmrun
      ((modm .|. shiftMask, xK_p), spawn "gmrun"),
      -- lock
      ((modm .|. shiftMask, xK_l), spawn "~/scripts/lock-now.sh"),
      -- sleep
      ((modm .|. shiftMask, xK_s), spawn "~/scripts/lock-now.sh suspend"),
      -- keyboard layout
      ((modm, xK_space), spawn "~/scripts/kb-switch.sh"),
      -- close focused window
      ((modm, xK_q), kill),
      -- Rotate through the available layout algorithms
      ((modm, xK_Tab), sendMessage NextLayout),
      -- Toggle temporary borderless fullscreen for the focused window (any layout)
      ((modm, xK_f), sendMessage $ MT.Toggle NBFULL),
      --  Reset the layouts on the current workspace to default
      ((modm .|. shiftMask, xK_space), setLayout $ XMonad.layoutHook conf),
      -- Resize viewed windows to the correct size
      ((modm, xK_n), refresh),
      -- Move focus to the next window
      -- , ((modm,               xK_Tab   ), windows W.focusDown)

      -- Directional focus, group-aware and wrapping (True = wrap around edges)
      ((modm, xK_h), focusDir L),
      ((modm, xK_j), focusDir D),
      ((modm, xK_k), focusDir U),
      ((modm, xK_l), focusDir R),
      -- Move focus to the master window
      ((modm, xK_m), windows W.focusMaster),
      -- Swap the focused window and the master window
      ((modm, xK_Return), windows W.swapMaster),
      -- Swap the focused window with the next window
      ((modm .|. shiftMask, xK_j), windows W.swapDown),
      -- Swap the focused window with the previous window
      ((modm .|. shiftMask, xK_k), windows W.swapUp),
      -- Resize: shrink/expand the master area
      ((modm .|. controlMask, xK_h), sendMessage Shrink),
      ((modm .|. controlMask, xK_l), sendMessage Expand),
      -- Resize: secondary dimension (ResizableTall)
      ((modm .|. controlMask, xK_j), sendMessage MirrorShrink),
      ((modm .|. controlMask, xK_k), sendMessage MirrorExpand),
      -- Merge focused window into the group in the given direction (SubLayouts)
      ((modm .|. controlMask .|. shiftMask, xK_h), sendMessage $ pullGroup L),
      ((modm .|. controlMask .|. shiftMask, xK_l), sendMessage $ pullGroup R),
      ((modm .|. controlMask .|. shiftMask, xK_k), sendMessage $ pullGroup U),
      ((modm .|. controlMask .|. shiftMask, xK_j), sendMessage $ pullGroup D),
      -- Merge all windows on the workspace into one tabbed group
      ((modm .|. controlMask, xK_m), withFocused (sendMessage . MergeAll)),
      -- Pop the focused window back out of its group
      ((modm .|. controlMask, xK_u), withFocused (sendMessage . UnMerge)),
      -- Cycle tabs within the focused group
      -- (shift+grave is taken by dunst history-pop, so reverse uses ctrl+grave)
      ((modm, xK_grave), onGroup W.focusDown'),
      ((modm .|. controlMask, xK_grave), onGroup W.focusUp'),
      -- Push window back into tiling
      ((modm, xK_t), withFocused $ windows . W.sink),
      -- Increment the number of windows in the master area
      ((modm, xK_comma), sendMessage (IncMasterN 1)),
      -- Decrement the number of windows in the master area
      -- (mod-period is taken by dunst context)
      ((modm .|. shiftMask, xK_comma), sendMessage (IncMasterN (-1))),
      -- Toggle the status bar gap
      -- Use this binding with avoidStruts from Hooks.ManageDocks.
      -- See also withEasySB from Hooks.StatusBar, which adds it for you.
      --
      -- , ((modm              , xK_b     ), sendMessage ToggleStruts)

      -- Audio controll using Fn + F1,F2,F3
      ((0, xF86XK_AudioMute), spawn "pactl set-sink-mute @DEFAULT_SINK@ toggle"),
      ((0, xF86XK_AudioLowerVolume), spawn "pactl set-sink-volume @DEFAULT_SINK@ -2%"),
      ((0, xF86XK_AudioRaiseVolume), spawn "pactl set-sink-volume @DEFAULT_SINK@ +2%"),
      ((modm .|. shiftMask, xK_minus), spawn "pactl set-sink-mute @DEFAULT_SINK@ toggle"),
      ((modm, xK_minus), spawn "pactl set-sink-volume @DEFAULT_SINK@ -2%"),
      ((modm, xK_equal), spawn "pactl set-sink-volume @DEFAULT_SINK@ +2%"),
      -- Playerctl
      ((modm .|. shiftMask, xK_i), spawn "~/scripts/playerctl.sh play"),
      ((modm .|. shiftMask, xK_u), spawn "~/scripts/playerctl.sh prev"),
      ((modm .|. shiftMask, xK_o), spawn "~/scripts/playerctl.sh next"),
      ((0, xF86XK_AudioPause), spawn "~/scripts/playerctl.sh play"),
      ((0, xF86XK_AudioPlay), spawn "~/scripts/playerctl.sh play"),
      ((0, xF86XK_AudioNext), spawn "~/scripts/playerctl.sh next"),
      ((0, xF86XK_AudioPrev), spawn "~/scripts/playerctl.sh prev"),
      -- Bluetooth devices
      -- requires `sudo apt-get install bluez-tools`
      ((modm, xK_b), spawn "notify-send -t 3000 --app-name 'bluetooth' \"$(~/scripts/blue-cmd.sh pause)\""),
      ((modm .|. shiftMask, xK_b), spawn "notify-send -t 3000 --app-name 'bluetooth' \"$(~/scripts/blue-cmd.sh play)\""),
      -- Slack/Chrome frozen on paste: answer the clipboard request they're stuck on
      ((modm .|. shiftMask, xK_v), spawn "~/scripts/clipboard-unstick.py"),

      --take a screenshot of entire display
      ((0, xK_Print), spawn "flameshot gui"),
      ((modm, xK_Print), spawn "flameshot full -p ~/Pictures/"),
      -- Quit xmonad
      ((modm .|. shiftMask, xK_q), io (exitWith ExitSuccess)),
      -- Recompile and restart xmonad, but only restart if the compile worked.
      -- On a compile error xmonad shows the errors itself (xmessage).
      ((modm .|. shiftMask, xK_r), spawn "xmonad --recompile && xmonad --restart")

      -- Dunst Keyboard Shortcuts
      , ((modm, xK_bracketright), spawn "dunstctl close")
      , ((modm, xK_bracketleft),  spawn "dunstctl close-all")
      , ((modm .|. shiftMask, xK_grave), spawn "dunstctl history-pop")
      , ((modm, xK_period), spawn "dunstctl context")
    ]
      -- mod-[1..9], Switch to workspace N
      -- mod-shift-[1..9], Move client to workspace N
      --
      ++ [ ((m .|. modm, k), windows $ f i)
           | (i, k) <- zip (XMonad.workspaces conf) [xK_1 .. xK_9],
             (f, m) <- [(W.greedyView, 0), (W.shift, shiftMask)]
         ]
      -- a basic CycleWS setup
      ++ [ ((modm, xK_i), nextWS),
           ((modm, xK_u), prevWS)
         ]

-- mod-{w,e,r}, Switch to physical/Xinerama screens 1, 2, or 3
-- mod-shift-{w,e,r}, Move client to screen 1, 2, or 3
--
-- ++
-- [((m .|. modm, key), screenWorkspace sc >>= flip whenJust (windows . f))
--     | (key, sc) <- zip [xK_w, xK_e, xK_r] [0..]
--     , (f, m) <- [(W.view, 0), (W.shift, shiftMask)]]

------------------------------------------------------------------------
-- Mouse bindings: default actions bound to mouse events
--
myMouseBindings (XConfig {XMonad.modMask = modm}) =
  M.fromList $
    -- mod-button1, Set the window to floating mode and move by dragging
    [ ( (modm, button1),
        ( \w ->
            focus w >> mouseMoveWindow w
              >> windows W.shiftMaster
        )
      ),
      -- mod-button2, Raise the window to the top of the stack
      ((modm, button2), (\w -> focus w >> windows W.shiftMaster)),
      -- mod-button3, Set the window to floating mode and resize by dragging
      ( (modm, button3),
        ( \w ->
            focus w >> mouseResizeWindow w
              >> windows W.shiftMaster
        )
      )
      -- you may also bind events to the mouse scroll wheel (button4 and button5)
    ]

------------------------------------------------------------------------
-- Layouts:

-- You can specify and transform your layouts by modifying these values.
-- If you change layout bindings be sure to use 'mod-shift-space' after
-- restarting (with 'mod-q') to reset your layout state to the new
-- defaults, as xmonad preserves your old layout settings by default.
--
-- The available layouts.  Note that each layout is separated by |||,
-- which denotes layout choice.
--
-- Makes setting the spacingRaw simpler to write.
-- The spacingRaw module adds a configurable amount of space around windows.
mySpacing :: Integer -> l a -> XMonad.Layout.LayoutModifier.ModifiedLayout Spacing l a
mySpacing i = spacingRaw False (Border i i i i) True (Border i i i i) True

tall = renamed [Replace "tall"]
    $ windowNavigation
    $ addTabs shrinkText myTabTheme
    $ subLayout [] Simplest
    $ mySpacing 8
    $ ResizableTall 1 (3/100) (1/2) []

full = renamed [Replace "full"]
    $ windowNavigation
    $ addTabs shrinkText myTabTheme
    $ subLayout [] Simplest
    $ mySpacing 8
    $ Full

grid = renamed [Replace "grid"]
    $ windowNavigation
    $ addTabs shrinkText myTabTheme
    $ subLayout [] Simplest
    $ mySpacing 8
    $ Grid (16 / 10)

threeColMid = renamed [Replace "threeColMid"]
    $ windowNavigation
    $ addTabs shrinkText myTabTheme
    $ subLayout [] Simplest
    $ mySpacing 8
    $ ThreeColMid 1 (3/100) (1/2)

mirror = renamed [Replace "mirror"]
    $ windowNavigation
    $ addTabs shrinkText myTabTheme
    $ subLayout [] Simplest
    $ mySpacing 8
    $ Mirror (ResizableTall 1 (3/100) (3/5) [])

-- tabs = renamed [Replace "tabs"]
--     $ tabbed shrinkText myTabTheme


-- setting colors for tabs layout and tabs sublayout.
myTabTheme =
  def
    { fontName = myFont,
      activeColor = "#33a38f",
      inactiveColor = "#1e1e1e",
      activeTextColor = "#282c34",
      inactiveTextColor = "#d0d0d0"
    }

myLayoutHook = avoidStruts $ mkToggle (single NBFULL) $ smartBorders $ myDefaultLayout
  where
    myDefaultLayout = tall
        ||| grid
        ||| threeColMid
        ||| full
        ||| mirror
        -- ||| tabs

------------------------------------------------------------------------
-- Window rules:

-- Execute arbitrary actions and WindowSet manipulations when managing
-- a new window. You can use this to, for example, always float a
-- particular program, or have a client always appear on a particular
-- workspace.
--
-- To find the property name associated with a program, use
-- > xprop | grep WM_CLASS
-- and click on the client you're interested in.
--
-- To match on the WM_NAME, you can use 'title' in the same way that
-- 'className' and 'resource' are used below.
--
myManageHook :: XMonad.Query (Data.Monoid.Endo WindowSet)
myManageHook =
  composeAll
    [ isDialog --> doCenterFloat,
      className =? "MPlayer" --> doFloat,
      className =? "Gimp" --> doFloat,
      className =? "Android Emulator - Pixel_3a_API_33_x86_64:5554" --> doFloat,
      resource =? "desktop_window" --> doIgnore,
      resource =? "kdesktop" --> doIgnore,
      className =? "Pavucontrol" --> doFloat,
      className =? "peek" --> doFloat,
      className =? "flameshot" --> doFloat,
      -- yazi as the file dialog (xdg-desktop-portal-termfilechooser): centered, 80% of the screen
      className =? "termfilechooser" --> doRectFloat (W.RationalRect 0.1 0.1 0.8 0.8),
      className =? "Slack" --> doShift wsChat,
      className =? "Emacs" --> doShift wsEmacs,
      className =? "zoom" --> doShift wsZoom
    ]

------------------------------------------------------------------------
-- Event handling

-- * EwmhDesktops users should change this to ewmhDesktopsEventHook

--
-- Defines a custom handler function for X Events. The function should
-- return (All True) if the default handler is to be run afterwards. To
-- combine event hooks use mappend or mconcat from Data.Monoid.
--
-- myEventHook = mempty

------------------------------------------------------------------------
-- Status bars and logging

-- xmobar, managed by XMonad.Hooks.StatusBar: started at startup, and killed
-- and restarted on every xmonad restart, so restarts never leave a second
-- bar behind. Workspace info goes to xmobar through the _XMONAD_LOG root
-- window property, which xmobar reads with its XMonadLog plugin.
myStatusBar = statusBarProp "~/.config/xmobar/launch.sh" (pure myXmobarPP)

myXmobarPP :: PP
myXmobarPP =
  xmobarPP
    { ppCurrent = xmobarColor "red" "" . wrap "→ " "", -- Current workspace in xmobar
      ppVisible = xmobarColor "white" "", -- Visible but not current workspace
      ppHidden = xmobarColor "white" "" . wrap "" "°", -- Hidden workspaces in xmobar
      ppHiddenNoWindows = xmobarColor "white" "", -- Hidden workspaces (no windows)
      ppSep = " | ", -- Separators in xmobar
      ppUrgent = xmobarColor "#C45500" "" . wrap "!" "!", -- Urgent workspace
      -- , ppTitle = xmobarColor "#b3afc2" "" . shorten 60     -- Title of active window in xmobar
      -- , ppOrder  = \(ws:l:t:ex) -> [ws]++ex++[t]
      -- Keep the workspaces, drop the layout name and window title.
      ppOrder = \fields -> take 1 fields ++ drop 3 fields
    }

------------------------------------------------------------------------
-- Startup hook

-- Perform an arbitrary action each time xmonad starts or is restarted
-- with mod-q.  Used by, e.g., XMonad.Layout.PerWorkspace to initialize
-- per-workspace layout choices.
--
-- By default, do nothing.
myStartupHook :: X ()
myStartupHook = do
  -- spawnOnce "setxkbmap -option 'caps:ctrl_modifier'"
  spawnOnce "xwallpaper --zoom ~/wallpapers/wall.jpg"
  spawnOnce "picom --config ~/.config/picom.conf"
  spawnOnce "dunst"
  spawnOnce "xfce4-power-manager"
  spawnOnce "xss-lock --transfer-sleep-lock -- ~/scripts/lock.sh"
  spawnOnce "1password --silent"
  spawnOnce "/usr/local/bin/emacs"
  -- Daemon for terminal emacsclient ($EDITOR, git); GUI Emacs stays standalone.
  spawnOnce "/usr/local/bin/emacs --daemon=$HOME/.emacs.d/server/server"
  spawn "/usr/bin/killall kmonad kanata || : && ~/.cargo/bin/kanata -c ~/.config/kanata/lenovo.kbd &"
  -- Best-effort auto-timezone, re-run on every restart so travel is picked up.
  -- Only sets it if the lookup actually returned one, so an offline boot doesn't
  -- run `timedatectl set-timezone ""`; capped with --max-time so it can't hang.
  spawn "tz=$(curl -s --max-time 5 ipinfo.io | jq -r .timezone); [ -n \"$tz\" ] && [ \"$tz\" != null ] && timedatectl set-timezone \"$tz\""

------------------------------------------------------------------------
-- Now run xmonad with all the defaults we set up.

-- Run xmonad with the settings you specify. No need to modify this.
--
main :: IO ()
main = do
  setEnv "LD_LIBRARY_PATH" "/usr/local/lib/" True
  -- Apps that would draw their toolkit's own file dialog ask the portal
  -- instead, which shows yazi (~/.config/xdg-desktop-portal/portals.conf):
  -- GTK 3 (LocalSend, ...), GTK 4, and Qt (the theme plugin is
  -- qt5-xdgdesktopportal-platformtheme, installed by setup.sh; Qt ignores the
  -- variable where the plugin is missing). The same three are in
  -- ~/.config/environment.d/50-portal-file-dialogs.conf for apps that systemd
  -- or D-Bus starts; keep them in sync.
  setEnv "GTK_USE_PORTAL" "1" True
  setEnv "GDK_DEBUG" "portals" True
  setEnv "QT_QPA_PLATFORMTHEME" "xdgdesktopportal" True
  xmonad $
    docks $ withSB myStatusBar $ ewmhFullscreen . ewmh $ withNavigation2DConfig myNav2DConfig $
      def
        { -- simple stuff
          terminal = myTerminal,
          focusFollowsMouse = myFocusFollowsMouse,
          clickJustFocuses = myClickJustFocuses,
          borderWidth = myBorderWidth,
          modMask = myModMask,
          workspaces = myWorkspaces,
          normalBorderColor = myNormalBorderColor,
          focusedBorderColor = myFocusedBorderColor,
          -- key bindings
          keys = myKeys,
          mouseBindings = myMouseBindings,
          -- hooks, layouts
          layoutHook = myLayoutHook,
          startupHook = myStartupHook,
          manageHook = (isFullscreen --> doFullFloat) <+> myManageHook <+> manageDocks
        }
      `additionalKeys` myAdditionalKeys
