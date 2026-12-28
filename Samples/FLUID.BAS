DEFINT I-N
OPTION BASE 0

CONST MAXP = 3500   ' Doubled because each character spawns 2 particles!
CONST g = 1!        ' Gravity
CONST P = 4!        ' Pressure
CONST V = 8!        ' Viscosity

' Spatial hash grid: 42 cols (-2..80) x 26 rows (-2..48) of 2x2 unit cells = 1092 cells
CONST GRIDW = 85
CONST GRIDH = 53
CONST MAXCELL = GRIDW * GRIDH

DIM px(MAXP) AS SINGLE, py(MAXP) AS SINGLE
DIM vx(MAXP) AS SINGLE, vy(MAXP) AS SINGLE
DIM vxV(MAXP) AS SINGLE, vyV(MAXP) AS SINGLE
DIM fx(MAXP) AS SINGLE, fy(MAXP) AS SINGLE
DIM dens(MAXP) AS SINGLE
DIM densP(MAXP) AS SINGLE
DIM invDens(MAXP) AS SINGLE
DIM cellIdx(MAXP) AS INTEGER
DIM fluidHead(-2 * GRIDW - 2 TO MAXCELL + 2 * GRIDW + 1) AS INTEGER
DIM wallHead(-2 * GRIDW - 2 TO MAXCELL + 2 * GRIDW + 1) AS INTEGER
DIM hasWall(MAXCELL) AS INTEGER
DIM nxt(MAXP) AS INTEGER
DIM GRID(79, 23) AS INTEGER
DIM WALLGRID(79, 23) AS INTEGER
DIM neighbouroffset(20) AS INTEGER
DIM charset(15) AS INTEGER

o = 0

FOR y = -2 TO 2
  FOR x = -2 TO 2
    IF x * x + y * y <= 5 THEN
      neighbouroffset(o) = y * GRIDW + x
      o = o + 1
    END IF
  NEXT x
NEXT y

' The 16-character marching-squares lookup table
s$ = " '`-.|//,\|\_\/#"

FOR i = 0 TO 15
  charset(i) = ASC(MID$(s$, i + 1, 1))
NEXT i

' --- 1. Read Initial Scene from File ---
OPEN "FLUID.TXT" FOR BINARY AS #1
n = 0
m = MAXP ' Insert walls from end, compact after
curX = 0!
curY = 0!

DO WHILE NOT EOF(1)
  ch$ = INPUT$(1, #1)
  c = ASC(ch$)
  IF c = 10 THEN
    ' Newline (LF): reset X, advance Y by 2
    curX = 0!
    curY = curY + 2!
  ELSEIF c = 13 THEN
    ' Ignore Carriage Return (CR)
  ELSE
    IF c > 32 AND n < m - 1 THEN
      ' Make '#' characters walls
      IF c = 35 THEN o = m: m = m - 1 ELSE o = n: n = n + 1
      px(o) = curX
      py(o) = curY

      IF c = 35 THEN o = m: m = m - 1 ELSE o = n: n = n + 1
      px(o) = curX
      py(o) = curY + 1!
    END IF
    curX = curX + 1!
  END IF
LOOP

CLOSE #1

CLS

' Group wall particles to the end of the array so they're easy to skip

nFluid = n
WHILE m < MAXP
  m = m + 1

  px(n) = px(m)
  py(n) = py(m)

  n = n + 1
WEND

' Preassign wall densities. Wall particles are very dense.
FOR i = nFluid TO n - 1
  dens(i) = 15
NEXT i

j = 0

DEF SEG = &HB800

' Walls will never move, so we can precolour them.
FOR o = 1 TO 3999 STEP 2
  POKE o, 9 ' Everything is water initially
NEXT o

FOR i = nFluid TO n - 1
  gx = FIX(px(i))
  gy = FIX(py(i) * .5)

  IF gx >= 0 AND gx < 80 AND gy >= 0 AND gy < 23 THEN
    o = gy * 160 + gx * 2 + 1

    ' Wall at this location
    POKE o, 8

    ' Particles render to the 2x2 block of screen characters around them
    POKE o + 160, 8

    IF gx < 79 THEN
      POKE o + 2, 8
      POKE o + 162, 8
    END IF
  END IF
NEXT i

' Precalculate wall grid
FOR c = LBOUND(wallHead) TO UBOUND(wallHead)
  wallHead(c) = -1
NEXT c

FOR i = nFluid TO n - 1
  cx = FIX(px(i)) + 1
  cy = FIX(py(i)) + 1
  IF cx < 0 THEN cx = 0 ELSE IF cx > GRIDW - 1 THEN cx = GRIDW - 1
  IF cy < 0 THEN cy = 0 ELSE IF cy > GRIDH - 1 THEN cy = GRIDH - 1
  c = cy * GRIDW + cx
  nxt(i) = wallHead(c)
  wallHead(c) = i
NEXT i

FOR i = 0 TO MAXCELL
  IF wallHead(i) <> -1 THEN
    FOR k = 0 TO 20
      c = i + neighbouroffset(k)

      IF c >= LBOUND(hasWall) AND c <= UBOUND(hasWall) THEN
        hasWall(c) = -1
      END IF
    NEXT k
  END IF
NEXT i

FOR i = nFluid TO n - 1
  ' Truncate toward zero
  gx = FIX(px(i))
  gy = FIX(py(i) * .5)

  IF gx >= 0 AND gx < 79 AND gy >= 0 AND gy < 23 THEN
    WALLGRID(gx, gy) = WALLGRID(gx, gy) OR 8
    WALLGRID(gx + 1, gy) = WALLGRID(gx + 1, gy) OR 4
    WALLGRID(gx, gy + 1) = WALLGRID(gx, gy + 1) OR 2
    WALLGRID(gx + 1, gy + 1) = WALLGRID(gx + 1, gy + 1) OR 1
  END IF
NEXT i

' --- 2. Main Simulation Loop ---
DO
  ' --- Build Spatial Grid ---
  FOR c = LBOUND(fluidHead) TO UBOUND(fluidHead)
    fluidHead(c) = -1
  NEXT c

  FOR i = 0 TO nFluid - 1
    cx = FIX(px(i)) + 1
    cy = FIX(py(i)) + 1
    IF cx < 0 THEN cx = 0 ELSE IF cx >= GRIDW THEN cx = GRIDW - 1
    IF cy < 0 THEN cy = 0 ELSE IF cy >= GRIDH THEN cy = GRIDH - 1
    c = cy * GRIDW + cx
    cellIdx(i) = c
    nxt(i) = fluidHead(c)
    fluidHead(c) = i
  NEXT i

  ' Pass 1: Compute Density
  FOR i = 0 TO nFluid - 1
    dens(i) = 1 ' self
  NEXT i

  FOR i = 0 TO nFluid - 1
    xi = px(i): yi = py(i)

    c0 = cellIdx(i)

    ' A. Same cell: check j > i to avoid self-check and double counting
    j = fluidHead(c0)
    WHILE j <> -1
      IF j > i THEN
        dx = xi - px(j)
        dy = yi - py(j)
        d2 = dx * dx + dy * dy
        IF d2 < 4! THEN
          w = SQR(d2) * .5 - 1
          w = w * w
          dens(i) = dens(i) + w
          IF j < nFluid THEN dens(j) = dens(j) + w
        END IF
      END IF
      j = nxt(j)
    WEND

    ' B. Four forward neighbour cells: check every j unconditionally
    '    Contribute density bidirectionally so we never have to
    '    check backward references.
    '
    ' Loop is unrolled to save a few cycles.

    j = fluidHead(c0 + 1)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + 2)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW - 2))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW - 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + GRIDW)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW + 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW + 2))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (2 * GRIDW - 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + 2 * GRIDW)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (2 * GRIDW + 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        w = w * w
        dens(i) = dens(i) + w
        dens(j) = dens(j) + w
      END IF
      j = nxt(j)
    WEND

    ' C. Wall neighbours
    IF hasWall(c0) THEN
      FOR k = 0 TO 20
        j = wallHead(c0 + neighbouroffset(k))
        WHILE j <> -1
          dx = xi - px(j)
          dy = yi - py(j)
          d2 = dx * dx + dy * dy
          IF d2 < 4! THEN
            w = SQR(d2) * .5 - 1!
            dens(i) = dens(i) + w * w
          END IF
          j = nxt(j)
        WEND
      NEXT k
    END IF
  NEXT i

  ' Pass 2: Compute Forces
  FOR i = 0 TO nFluid - 1
    fx(i) = 0!
    fy(i) = g
    invDens(i) = 1! / dens(i)
    vxV(i) = vx(i) * V
    vyV(i) = vy(i) * V
    densP(i) = dens(i) * P
  NEXT i

  FOR i = 0 TO nFluid - 1
    xi = px(i): yi = py(i)
    di = dens(i): diInv = invDens(i)
    vxiV = vxV(i): vyiV = vyV(i)
    threeMinusDiP = (3! - di) * P
    fxi = fx(i): fyi = fy(i)
    c0 = cellIdx(i)

    ' A. Fluid collisions (same cell)
    j = fluidHead(c0)
    WHILE j <> -1
      IF j > i THEN
        dx = xi - px(j)
        dy = yi - py(j)
        d2 = dx * dx + dy * dy
        IF d2 < 4! THEN
          w = SQR(d2) * .5 - 1!
          press = threeMinusDiP - densP(j)
          dfx = w * (dx * press + vxiV - vxV(j))
          dfy = w * (dy * press + vyiV - vyV(j))
          djInv = invDens(j)

          fxi = fxi + dfx * diInv
          fyi = fyi + dfy * diInv

          fx(j) = fx(j) - dfx * djInv
          fy(j) = fy(j) - dfy * djInv
        END IF
      END IF
      j = nxt(j)
    WEND

    ' B. Fluid collisions (forward cells) (symmetric)
    '
    ' Loop is unrolled to save a few cycles.

    j = fluidHead(c0 + 1)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + 2)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW - 2))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW - 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + GRIDW)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW + 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (GRIDW + 2))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (2 * GRIDW - 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + 2 * GRIDW)
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    j = fluidHead(c0 + (2 * GRIDW + 1))
    WHILE j <> -1
      dx = xi - px(j)
      dy = yi - py(j)
      d2 = dx * dx + dy * dy
      IF d2 < 4! THEN
        w = SQR(d2) * .5 - 1!
        press = threeMinusDiP - densP(j)
        dfx = w * (dx * press + vxiV - vxV(j))
        dfy = w * (dy * press + vyiV - vyV(j))
        djInv = invDens(j)

        fxi = fxi + dfx * diInv
        fyi = fyi + dfy * diInv

        fx(j) = fx(j) - dfx * djInv
        fy(j) = fy(j) - dfy * djInv
      END IF
      j = nxt(j)
    WEND

    ' C. Wall collisions
    IF hasWall(c0) THEN
      press = (-12! - di) * P
      FOR k = 0 TO 20
        j = wallHead(c0 + neighbouroffset(k))
        WHILE j <> -1
          dx = xi - px(j)
          dy = yi - py(j)
          d2 = dx * dx + dy * dy
          IF d2 < 4! THEN
            scale = (SQR(d2) * .5 - 1!) * diInv
            fxi = fxi + scale * (dx * press + vxiV)
            fyi = fyi + scale * (dy * press + vyiV)
          END IF
          j = nxt(j)
        WEND
      NEXT k
    END IF

    fx(i) = fxi
    fy(i) = fyi
  NEXT i

  ' Clear Screen Buffer
  ERASE GRID

  ' Pass 3: Integrate Positions & Populate Bitmask Grid
  ' - Fluid: Particles move
  FOR i = 0 TO nFluid - 1
    vx(i) = vx(i) + fx(i) * .1
    vy(i) = vy(i) + fy(i) * .1
    px(i) = px(i) + vx(i)
    py(i) = py(i) + vy(i)

    ' Truncate toward zero
    gx = FIX(px(i))
    gy = FIX(py(i) * .5)

    IF gx >= 0 AND gx < 79 AND gy >= 0 AND gy < 23 THEN
      GRID(gx, gy) = GRID(gx, gy) OR 8
      GRID(gx + 1, gy) = GRID(gx + 1, gy) OR 4
      GRID(gx, gy + 1) = GRID(gx, gy + 1) OR 2
      GRID(gx + 1, gy + 1) = GRID(gx + 1, gy + 1) OR 1
    END IF
  NEXT i

  ' Pass 4: Render to Screen
  LOCATE 1, 1
  o = 0
  FOR gy = 0 TO 22
    FOR gx = 0 TO 79
      POKE o, charset(GRID(gx, gy) OR WALLGRID(gx, gy))
      o = o + 2
    NEXT gx
  NEXT gy
LOOP WHILE INKEY$ = ""

