# Changelog

Each version lists Feature, Fix, and Changed. Tag notes and the GitHub release use the same groups.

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
