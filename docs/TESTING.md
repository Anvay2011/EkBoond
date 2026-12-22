# Testing

| Measurement | Value | How |
|---|---|---|
| Detection time | about 28 ms a frame (about 25 fps) | YOLOv11s on a laptop, bench test |
| Valve opening time | 20 ms | Datasheet |
| Camera to nozzle | about 48 ms | Estimated: detection + valve |
| Herbicide saved | 33–67% | Grid model, depending on weed cover |

## Weed model

Scores stored in `detector/weed_model.pt` from its training run, on the validation images:

| Metric | Value |
|---|---|
| mAP50 | 0.974 |
| mAP50-95 | 0.69 |
| Precision | 0.968 |
| Recall | 1.00 |

There is one class, `weed`. The images come from our own captures, so expect lower scores on other fields, plants and light.

## Frozen video test

A fake board sent video with a weed in view, then froze while the valve was open. The laptop sent "close" about 1 s after the last frame. Before this check was added, it kept sending "open" and only the board's 8 s limit stopped the spray.

This was run on a computer with a simulated board, not on the sprayer.

## Not yet measured

Herbicide saving in a real field trial.
