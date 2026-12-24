# Airfoil tools

Scripts for converting, plotting and rotating airfoil geometry before it goes into an OpenFOAM case.

| File | What it does |
|---|---|
| `airfoil_converter.m` | Converts between `.dat`, `.txt`, `.csv` and `.obj`, with a window or from a script |
| `plot_airfoils.m` | Plots one or more airfoils with thickness and camber |
| `rotate_wing.py` | Rotates an `.obj` wing to an angle of attack |
| `csvtoobj.m` | Converts every `.csv` in the current folder to `.obj` |

## Requirements

- MATLAB R2020b or newer, no toolboxes. Tested on R2025b.
- Python 3 for `rotate_wing.py`. Its `--plot` option also needs `matplotlib`.

## Typical workflow

1. Convert the airfoil to `.obj` with `airfoil_converter`.
2. Check the shape with `plot_airfoils`.
3. Rotate it to each angle of attack with `rotate_wing.py`.
4. Copy the result into the case's `constant/geometry` folder and make sure the file name matches the one in `system/snappyHexMeshDict`.

## Converting: `airfoil_converter.m`

Run this in MATLAB from this folder to open the window:

```matlab
airfoil_converter
```

Add files, choose the output format and click **Convert**. The results box shows one line per file.

To convert without the window:

```matlab
airfoil_converter('n0012.csv', 'obj')
airfoil_converter({'n0012.csv', 'n2414.csv'}, 'obj', 'output', 1, true)
```

The arguments are `files, format, outDir, span, overwrite`:

| Argument | Default | Meaning |
|---|---|---|
| `outDir` | `''` | Existing output folder; empty means next to each input file |
| `span` | `1` | Wing extent along z, `.obj` only |
| `overwrite` | `false` | Replace output files that already exist |

- An input file is never replaced by its own output.
- Coordinates are not scaled or rotated.
- `.obj` files hold 6 decimals and text files hold 7.
- Read the notes in the results: `WARNING: large gap` means the source file probably has a bad point.

## Plotting: `plot_airfoils.m`

```matlab
plot_airfoils
```

Select one or more files in any of the four formats. The script draws the geometry, thickness and camber, and prints the maximum values.

Options at the top of the script:

| Option | Default | Meaning |
|---|---|---|
| `normalizeChord` | `true` | Move the leading edge to x = 0 and scale the x-length to 1 |
| `showPoints` | `false` | Mark the coordinate points |
| `plotCamber` | `true` | Draw the camber line on the geometry plot |
| `nInterp` | `200` | Points used for thickness and camber |
| `saveFigs` | `false` | Save PNGs next to the first file |

Thickness and camber are measured vertically, so **they are wrong for rotated airfoils**. Use the unrotated file for those values, and set `normalizeChord = false` to see a rotated airfoil at true size.

The script clears the workspace and closes open figures when it starts.

## Rotating: `rotate_wing.py`

```bash
# rotate by 10 degrees about the origin
python rotate_wing.py n0012.obj naca0012_aoa10.obj --pivot 0 0 --aoa 10 --plot check.png

# find the area centroid, to use as the pivot instead
python rotate_wing.py --find-centroid n0012.obj
```

- A positive angle tips the leading edge up, with the flow in +x.
- `--pivot` is required. Use `0 0` to rotate about the leading edge of an airfoil that starts at the origin.

## Batch conversion: `csvtoobj.m`

Converts every `.csv` in MATLAB's current folder to `.obj` with a span of 1. **It overwrites existing `.obj` files without asking.** `airfoil_converter` does the same job with more checks.

## File formats

**Text files (`.dat`, `.txt`, `.csv`)** hold an optional name line, then x and y columns separated by spaces, tabs, commas or semicolons. Two layouts are common:

- **Selig:** one loop, trailing edge → upper → leading edge → lower → trailing edge.
- **Lednicer:** a line with the number of upper and lower points (such as `66. 66.`), then each surface from leading edge to trailing edge.

The converter reads both, and also Lednicer files without the count line. It always writes Selig order. `plot_airfoils.m` cannot calculate thickness for Lednicer files without the count line, so convert those first.

**`.obj` files** must be an airfoil extruded along z with two matching layers of points, as these tools write them. Other 3D meshes are rejected. The wing has no end caps.

## Known problems

These files are in the main project, not in this repository:

- **`Airfoil_data/csv2obj.m`** is an old converter that turns the Lednicer count line into a real point, leaving a spike far from the wing. Use `airfoil_converter.m` instead.
- **`Airfoil_data/naca23015.csv`** has a corrupt last row and missing values. Do not use it until the source is fixed.
- **`dsma523a.csv`, `e340.csv` and `e378.csv`** in `Airfoil_data` have upper and lower surfaces that cross slightly. Check them before meshing.

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).
