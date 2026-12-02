# Zartock Ignore List Indicator

Draws a big red X on the party and raid frames of anyone on your ignore list,
and marks them in the group browser.

When a group finder group fills up, you would otherwise have to read every
name to see whether someone you have ignored got in. With this addon they
stand out at a glance, and you can spot them before you even join.

## Features

- A big red X across the frame of every ignored player in your group.
- In the group browser, listings with an ignored player get a red tint. An
  ignored leader's name is shown in red and struck through, and a group with
  an ignored member gets a red X over its group icon.
- When you hover over a listing, ignored players in it are shown in red and
  struck through.
- Updates straight away when you ignore or unignore someone, even in combat.
- Works with the default party and raid frames and the default group browser,
  with no setup.

## Commands

| Command     | What it does                                                          |
| ----------- | --------------------------------------------------------------------- |
| `/zii test` | Marks every group member and every group browser listing so you can see how it looks. Type it again to turn it off. |
| `/zii list` | Prints the names of the ignored people in your group.                 |

## Good to know

Only the default Blizzard party and raid frames and group browser are
supported, not replacements from other addons.

In some situations, such as during boss fights, the game hides names from
addons. A frame then keeps whatever mark it had and catches up once the names
can be read again, usually after combat.

## Feedback

Found a bug or have a suggestion? Please open an issue on the project's
GitHub page.
