# Changelog

Each version lists Feature, Fix, and Changed. Tag notes and the GitHub release use the same groups.

## 1.1.16

### Fix
- Folding the docked guide now also hides Polestar's target button, target rows, and action buttons (out of combat), and restores them when unfolding.

## 1.1.15

### Feature
- Added Simplified and Traditional Chinese (`zhCN` / `zhTW`) translations for settings, tooltips, and addon notes.
- Added **Hide arrow and map pins when folded** under Guide. Folding the guide hides Polestar's arrow, route pins, and while-here notices without changing Polestar's own pause setting.
- Added an **A** quick-toggle icon (**Auto turn-in icon**, on by default) in the icon bar under the guide title to toggle Polestar's automatic quest turn-in.

### Fix
- Kept the step counter and arrows (`< 30 / 86 >`) aligned on the left so they no longer shift into the **A** button after step updates.
- Hid the seasonal hat attached to Polestar's hidden emblem on the docked navigator bar.

## 1.1.14

### Fix
- Below the quest list, the bar under the guide title and the footer stay inside the guide.
- Below the quest list, the tab column and the target flyout chevron stay on the guide.

## 1.1.13

### Feature
- Target flyout off leaves targeting and the action buttons entirely to Polestar. Daylight does not host, park, or skin them, and the guide keeps Polestar's own button strip.

### Fix
- The level-up notice buttons use a lighter shadow.
- Move the target flyout keeps the chevron and the shadow on the box. Dragging the box moves the target list and the action buttons.

## 1.1.12

### Feature
- Help in the Target flyout settings opens a card with the Daylight Polestar header. It says which switches belong together when the flyout is on, and when it is off.

### Fix
- With Polestar's Dock to window off, Daylight Polestar no longer parks targeting and the action buttons when target flyout is on. The flyout tab stays hidden and those buttons keep Polestar's saved positions when the quest tracker opens.
- Target rows keep Polestar's own look. Daylight's dark button box stays off those rows so the names sit on the row without a second frame.

## 1.1.11

### Feature
- The level-up notice sits in the center of the screen as its own window, in the quest tracker's look. Level-up notice can follow Polestar's Where it shows instead.
- Target flyout in the settings turns the flyout off. Targeting, quest items and the other action buttons then stay where Polestar places them.
- Hide background clears the target flyout's background and shadow. The settings are grouped as Guide, Target flyout, Quest list, Look and Text.
- Move the target flyout lets the fold tab be dragged. The bottom left of the guide stays the default. Reset flyout position, or a right-click on the tab, puts it back there.
- The level-up notice can be scaled, and Move the level-up notice lets the card be dragged. The center of the screen stays the default. Reset level-up notice position puts it back there.
- 8 performance improvements. The flyout and its buttons update when the fade, the mouse, the slide or a button position changes. The bags are read again when they change, and a quest item icon is requested once. Button skins, the level-up notice and the guide accent are painted again when their look changes.

### Fix
- With Daylight SPF off, Shortest Path Forever's journey sits under the quest list with the same Gap between boxes, its own width, and the quest list's left edge.
- A quest's use item gets Daylight's item button when it is in the bags, even if the quest log does not report it. Discipline's Executor's Motivator is one of those.
- The target flyout keeps its chevron, sizes to the buttons and targets it shows, and opens with those icons. Dock to Window lays them in a row, otherwise a column. With the flyout off, that row stays only as tall as the buttons. The bag button shows only when Polestar's bag space is low.
- With targets in the open flyout, the quest item stays in the flyout. The buttons and target rows stay above the flyout background.

## 1.1.10

### Feature
- Guide position puts the guide above the journey and the quest list, or below the quest list. Below leaves the quest list in place. With Daylight SPF, the journey stays above the quest list. Idea from Camurabi, thank you very much.
- A fold tab at the bottom left of the guide holds the target list and the action buttons. Click the tab to open or fold it, with the same slide as Daylight's panels. The tab and the list use the quest tracker's background, with the same 1 pixel gap as the tab column. Target flyout on mouseover keeps the tab hidden until the mouse is over the tracker.

### Fix
- The buttons and the target rows use Daylight's button border.
- The tab column uses the quest tracker's background. With that background off, the column stays clear.
- The target list and its fold tab take the quest tracker's shadow all around.
- The guide no longer keeps an empty strip under the progress bar for the buttons that sit in the flyout.
- The bag space icon is a little smaller in the open flyout, and hidden while the flyout is closed.
- The bag space icon sits in the top right of the flyout, with the same inset as the target mark on the left.
- The target rows and buttons stay in the flyout from the moment the world loads.
- The flyout is only as wide as the target rows. The bag icon no longer stretches it to the guide's width.

## 1.1.9

### Feature
- Match Daylight's accent paints the docked guide's ticks, bars and highlights in Daylight UI's accent. Off keeps Polestar's accent.
- Gap between boxes puts the same space under the guide and between the journey and the quest list. Default is 0.
- If Polestar's guide window is missing, the settings and chat say so. The guide stays in Polestar's own window.
- Turning Compact or Super compact on while the guide is on the tracker prints that it stays off there.

### Fix
- Compact and Super compact stay off while the guide is on the tracker. Polestar's own window keeps the mode you chose.
- Reading Polestar's settings for the dock stops after the first error. The guide then uses Polestar's own values.
- After a font change or a login, the guide text is set again so it does not stay blank. Shared fonts keep the `Interface\AddOns\` path Polestar expects.
- Chinese and Korean names keep Polestar's script font, so they stay readable.
- With the quest list off, the scroll bar, item buttons and All / This zone stay hidden with the list.
- After a reload the docked guide keeps the layout a setting change applies, including the completion bar under the guide.
- Only the current step hides and shows Up next every time it is turned on or off.

### Changed
- The quest tracker is found through Daylight UI's frame API. List updates use Daylight UI's hooks.

## 1.1.8

### Feature
- After an update, What's new shows the changelog and a page for each installed plugin. `/valixx news` opens it again.

### Fix
- A long guide title uses at most two lines in the tracker header. The rest is cut off with an ellipsis.

## 1.1.7

- A welcome window lists Names, Polestar, BFC, and QoL, with install state, version, settings, and a copy link. `/valixx` opens it again.
- Welcome versions keep their dots. A companion that is installed shows green, even when it has not loaded.
- A long guide title wraps in the tracker header instead of being cut off.

## 1.1.5

- The completion bar can sit under the icons, under the guide with the percent, or stay off.

## 1.1.4

- Open guides sit in a column just left of the tracker, in the tracker's own panel. The active guide is marked, and + opens another.
- Tabs on mouseover keeps that column hidden until the pointer is over the tracker. It shows only while the tracker is visible, and leaves with the tracker's fade.
- The guide name on the header has its own size, in pixels.
- The progress bar stays at the bottom of the visible guide. Past that room, the goals scroll inside it.
- Back and forward sit by the step count. The emblem is not drawn there, and the icons in that bar have more space between them.

## 1.1.3

- The docked guide keeps Polestar's icon bar, goal ticks, and While you're here. A second open guide keeps the tab strip so you can switch.

## 1.1.2

- The plugin list shows Valixx's Polestar. The addon also loads on interface 16002.

## 1.1.1

- From Daylight UI API 1.30 the settings stay in this addon's own section. On API 1.29 they stay under Valixx's.
- The guide hides its journey row while Daylight SPF already shows one.

## 1.1.0

- Settings sit under Valixx's in Daylight UI 3.0.
- The addon list groups this addon under Valixx's.

## 1.0.0

- Docks Polestar's guide on the Daylight UI quest tracker, above the journey and the quest list.
- Header, accent line and chevron follow the quest tracker. Click the header to fold the guide.
- Skip, choose guide, and menu sit on the header.
- Only the current step, automatic height, and a maximum-height cap.
- Match the quest tracker's font, or set a font and separate sizes for quest text and objectives.
- Show or hide the quest list under the guide without turning Daylight's tracker off.
- Quest tooltips follow Polestar's own switch.
