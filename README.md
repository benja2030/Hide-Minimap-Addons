# Minimap Addon Organizer

A World of Warcraft addon that adds one button to the minimap. Left-click it to collapse all your other minimap addon buttons into it, or to fan them back out, with a smooth animation. Right-click it to open the options.

## Install

Download the latest `MinimapAddonOrganizer-vX.Y.Z-forever.zip` from the Releases page and extract it into:

```
World of Warcraft\<game folder>\Interface\AddOns\
```

You should end up with `Interface\AddOns\MinimapAddonOrganizer\MinimapAddonOrganizer.toc`. The folder's name must match the `.toc` file's name.

If the addon list says **Out of date**, run `/dump select(4, GetBuildInfo())` in game and put that number on the `## Interface:` line of `MinimapAddonOrganizer.toc`.

## Usage

| Action | Result |
| --- | --- |
| Left-click | Collapse / expand the buttons |
| Right-click | Open the options |
| Drag | Move the button around the minimap |

### Options

- **Layout:** arrange the buttons around the minimap (clockwise or counter-clockwise) or in a row or column. You can also set the spacing, the distance from the minimap and how many buttons go in each row.
- **Animation:** set the duration (speed), the cascade delay between buttons, the motion curve (Linear, Smooth, Silky, Long glide, Springy), and turn fade and grow on or off. **Preview** plays the animation once each way.
- **Buttons:** change the order with the arrows, or untick a button to leave it alone. Use **Sort A-Z** to sort them and **Rescan** to look for new buttons.

### Slash commands

- `/mao`: open the options
- `/mao toggle`: collapse / expand
- `/mao rescan`: look for new minimap buttons
- `/mao add <FrameName>`: manage a button that wasn't detected automatically (find its name with `/fstack`)
- `/mao reset`: move the toggle button back to its default spot

## Releasing

Push a version tag, or run **Actions > Release > Run workflow** on GitHub and type the version:

```
git tag v1.0.0
git push origin v1.0.0
```

The workflow builds `MinimapAddonOrganizer-v1.0.0-forever.zip` (with the version written into the `.toc`) and publishes it as a GitHub release.
