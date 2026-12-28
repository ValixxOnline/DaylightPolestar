# Daylight Polestar

Polestar's guide on the Daylight UI quest tracker, above the journey and the quest list, or below the quest list.

![Daylight Polestar](Screenshots/banner.png)

The guide frame stays Polestar's. It takes the tracker's width, header, accent line and chevron, and it folds with the header. Above the quest list, Daylight SPF's journey row and the quest list stay underneath. Below the quest list, the journey stays above the quests and the guide sits under them. Compact and Super compact stay off on the tracker; Polestar's own window keeps the mode you chose. Turning either on prints a chat line that it stays off on the tracker.

![Tracker](Screenshots/tracker.png)

## Requirements

- [Daylight UI](https://www.curseforge.com/wow/addons/daylightui)
- [Polestar](https://www.curseforge.com/wow/addons/polestar)
- Daylight UI Quests, if you use Daylight's quest tracker
- Optional: [Daylight SPF](https://www.curseforge.com/wow/addons/daylight-spf) for the journey row under the guide

WoW: Forever, interface `16001`.

## Install

1. Install Daylight UI, Daylight UI Quests and Polestar.
2. Copy the `DaylightPolestar` folder into `Interface/AddOns`.
3. Enable **Daylight Polestar** at the character select screen.
4. `/reload`.

`/dui` opens Daylight UI's options. From API 1.30, choose **Daylight Polestar**. The settings live on the Tracker page. On API 1.29 they sit under **Valixx's**, on **Polestar**.

## Tracker

| Setting | What it does |
| --- | --- |
| Show the guide on the quest tracker | Docks the guide. Click the header to fold it. If Polestar's guide window is missing, the settings say so and the guide stays in Polestar's own window. |
| Guide position | Above puts the guide over the journey and the quest list. Below puts it under the quest list and leaves the list in place. |
| Target flyout | The fold tab holds targeting, quest items and the other action buttons while Polestar's Dock to window is on. Off hides the flyout and leaves those buttons entirely to Polestar. Help opens the card that names both paths. |
| Target flyout on mouseover | The fold tab stays hidden until the mouse is over the tracker. |
| Hide background | The target list, its fold tab and their shadow stay clear. Off uses the quest tracker's background while that background is on. |
| Move the target flyout | Drag the flyout box, or the fold tab with the chevron, to place the target list and the action buttons. Until it is moved, it stays at the bottom left of the guide. |
| Reset flyout position | Puts the target flyout back at the bottom left of the guide. A right-click on the fold tab does the same. |
| Only the current step | The tracker keeps the step you are on. Earlier steps, up next, and the step notes stay in Polestar's own window. |
| Show the quest list | Hides the quest rows, their scroll bar, item buttons and All / This zone under the guide. The guide stays. Daylight's own tracker switch is a different control: it turns the whole tracker off. |
| Automatic height | The guide grows with the step. The quest list keeps a minimum below it. |
| Maximum height | Used when automatic height is off. 120–600 px, then the guide scrolls. |
| Quest tooltips | The mob, item and object tooltip that names the quest. This is Polestar's switch: turning it off here turns it off there too. |
| Match Daylight's accent | Ticks, bars and highlights in the docked guide use Daylight UI's accent. Off keeps Polestar's accent. The tracker header and tabs always use Daylight's accent. |
| Gap between boxes | Space between the guide, the journey and the quest list, in pixels. 0 keeps the boxes touching. |
| Level-up notice | Center of the screen shows the heads-up card on its own. Polestar's setting leaves Where it shows to Polestar. |
| Level-up notice scale | Size of that card while it is in the center. 1 keeps Polestar's size. |
| Move the level-up notice | Drag the card to place it. Until it is moved, it stays in the center of the screen. |
| Reset level-up notice position | Puts the card back in the center of the screen. |

## Text

**Match the quest tracker** is the default. Quest lines use the tracker's title size, objectives use its objective size, and the letters stay that size on screen.

Turn the match off to pick a font, a quest-text size and an objective size (9–22 px). Chinese and Korean names keep a font that can draw them.

## Header

The header shows the guide range and title. A long title uses at most two lines, and the rest is cut off with an ellipsis. Click the header to fold the guide. The three buttons on the right are:

- **Skip this step**
- **Choose guide**
- **Menu**

With Daylight's tracker background on, the guide box lines up with the quest box.

## Slash

`/valixx` opens the welcome window: which of these plugins are installed, their versions, settings, and links. `/valixx news` opens What's new. Fold the guide from its header. The rest is in Daylight UI's options.

## Deutsch

Daylight Polestar setzt Polestars Guide auf den Quest-Tracker von Daylight UI, über der Reise und der Questliste oder unter der Questliste. Der Guide behält Polestars Fensterinhalt und bekommt Daylights Kopfzeile, Akzentlinie und Chevron. Einklappen geht über die Kopfzeile. Die Zielliste und die Aktionsbuttons liegen in einem Flyout unten links am Guide. Mit **Move the target flyout** lässt sich das Flyout verschieben. Ohne eigene Position bleibt es an dieser Kante.

Ab API 1.30 liegen die Optionen in den Daylight-UI-Einstellungen unter **Daylight Polestar**. Auf API 1.29 liegen sie unter **Valixx's**, Seite **Polestar**. **Match the quest tracker** ist die Schriftvoreinstellung. **Automatic height** lässt den Block mit dem Schritt mitwachsen. **Show the quest list** blendet nur die Questliste unter dem Guide aus.

## License

All rights reserved.

Daylight UI and Polestar are separate addons and keep their own licenses. This plugin does not ship their code or their media.
