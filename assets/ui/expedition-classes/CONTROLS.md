# Expedition Classes — revision 2 control paths

The authored SurfaceGui is `StarterGui.ExpeditionClassesUI`. At runtime, operate on the player's `PlayerGui.ExpeditionClassesUI` copy. These are instance targets for future controllers; no event-driven controller or gameplay logic has been installed.

## Class list

`Root.ClassListSection.ListViewport.ClassList` is the ScrollingFrame. Clone an existing class ImageButton into it and set its `ClassId`, `LayoutOrder`, icon, and text in both visual variants. Buttons remain **410 × 96** with **12px** gaps. The native layout computes the content height and caps the visible window at **636px**. The class-count label stays outside the scroller at `Root.ClassListSection.Classcount` and should be updated by the future data controller.

Do not add a UISizeConstraint to this ScrollingFrame: in the tested Studio build it also caps automatic canvas height, preventing overflow scrolling. `ListViewport.ViewportLayout` and `ClassList.ViewportShrink` cap the viewport without capping the canvas. The row layout itself has no flex, so it never resizes buttons.

## Class selection

Each class ImageButton has `Variants.Unselected` and `Variants.Selected` Frames. Both contain `Background`, `Icon`, `ClassName`, `Role`, and `Index`. Show exactly one variant. Keeping input connections on the outer ImageButton avoids reconnecting them when the visual state changes. The `VisualState` attribute is descriptive authoring metadata; it does not automatically switch visibility.

```lua
row.Variants.Selected.Visible = isSelected
row.Variants.Unselected.Visible = not isSelected
row:SetAttribute("VisualState", isSelected and "Selected" or "Unselected")
```

## Class attributes

The five rows are under `Root.ClassDetails.Attributes`, named `Survivability`, `Mobility`, `Combat`, `Utility`, and `ResourceEfficiency`. Each has `Label`, `ValueLabel`, and a native `Track` Frame. The Track contains ten background `Segment01`–`Segment10` Frames and `FillClip`, which contains a fixed-size `Fill` Frame with ten foreground segments. The five bars are independent.

The data module can supply a value and maximum; a presentation controller can apply them without recreating the bar:

```lua
statRow.Track.FillClip.Size = UDim2.fromScale(math.clamp(value / maximum, 0, 1), 1)
statRow.ValueLabel.Text = tostring(value)
```

Validate a positive maximum before division. Keep `FillClip.Fill` at 330 × 14; changing only the clip width preserves segment width and spacing, including fractional values. The `Value` and `Maximum` attributes currently hold sample values and are not watched by a script.

## Unlock action

`Root.ActionSlot.PrimaryAction` is the outer ImageButton. Its `Variants` contains `Affordable` and `Unaffordable`. The latter is genuinely grey, including its border, label, price, divider, and currency symbol. It is a native visual variant and needs no additional PNG upload.

```lua
button.Variants.Affordable.Visible = canAfford
button.Variants.Unaffordable.Visible = not canAfford
button.Interactable = canAfford
button.Selectable = canAfford
button:SetAttribute("VisualState", canAfford and "Affordable" or "Unaffordable")
```

Both variants have `Label`, `Price`, `CurrencyIcon`, and `PriceDivider`. Set dynamic price text in both. The button is centered in an 84px-high slot and is 60px high, leaving **12px above and below**. Tween the existing `PrimaryAction.ClickScale.Scale`; a 1.1 scale was tested and still leaves 9px above and below. No click tween is running yet. Affordability presentation does not replace server validation of an eventual unlock request.

## Reproduction and verification

In the intended UI for moon place, run the saved Edit-mode `assemble-studio.luau` once, then `update-studio-v2.luau`. Both reject unintended targets or duplicate application. They create or change instances only and are not runtime scripts.

Play-copy checks covered 0, 2, 6, and 10 rows; mouse-wheel overflow to the last row; fixed row dimensions; selected/unselected visibility; 0%, 35%, and 100% fills; grey disabled input versus enabled input; and scale-animation clearance. Test-only rows and event listeners were removed by stopping Play. See `studio-verification-v2.json` for measured results.
