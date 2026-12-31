DECLARE SUB C64DivRaw (a$, b$, e%, s%, qHi&, qLo&, qG%)
DECLARE FUNCTION C64FOUT$ (b$)
DECLARE FUNCTION C64FIN$ (s$)
DECLARE FUNCTION C64ADD$ (a$, b$)
DECLARE FUNCTION C64SUB$ (a$, b$)
DECLARE FUNCTION C64MUL$ (a$, b$)
DECLARE FUNCTION C64DIV$ (a$, b$)
DECLARE FUNCTION C64RND$ (n$)

DECLARE SUB C64Int32 (b$, mHi&, mLo&)
DECLARE SUB C64UnpackRaw (b$, expVal%, signBit%, mHi&, mLo&)
DECLARE SUB C64AddToRaw (a$, e%, s%, hi&, lo&, g%)
DECLARE SUB C64MulRaw (a$, b$, e%, s%, hi&, lo&, g%)
DECLARE FUNCTION C64CmpRaw% (a$, b$)
DECLARE FUNCTION C64NormRoundPack$ (expVal%, signBit%, mHi&, mLo&, guard%)
DECLARE FUNCTION C64NormNoRoundPack$ (expVal%, signBit%, mHi&, mLo&, guard%)

DECLARE SUB Shr40 (mHi&, mLo&, guard%, shiftCount%)
DECLARE SUB Shl40 (mHi&, mLo&, guard%)
DECLARE SUB Neg40 (mHi&, mLo&, guard%)
DECLARE SUB Add40 (aHi&, aLo&, aG%, bHi&, bLo&, bG%, carryOut%)

DECLARE FUNCTION Hex5$ (b$)

one$ = CHR$(&H81) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0)          '  1.0
negOne$ = CHR$(&H81) + CHR$(&H80) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0)      ' -1.0

DEF FNfmt$ (n$) = Hex5$(n$) + " " + C64FOUT$(n$)

CLS

PRINT "--- Cold-Start C64 Sequence (RND(1) x 3) ---"
PRINT "1: "; FNfmt$(C64RND$(one$))     ' Expected: 7E 3E 04 7E 4E (.185564016)
PRINT "2: "; FNfmt$(C64RND$(one$))     ' Expected: 7C 40 18 C8 69 (.0468986348)
PRINT "3: "; FNfmt$(C64RND$(one$))     ' Expected: 80 53 E7 04 89 (.827743801)

PRINT
PRINT "--- Reseeded with RND(-1), then RND(1) x 2 ---"
PRINT "1: "; FNfmt$(C64RND$(negOne$))  ' Expected: 68 00 81 00 00 (2.99196472E-08)
PRINT "2: "; FNfmt$(C64RND$(one$))     ' Expected: 7F 28 55 F7 6B (.328780872)
PRINT "3: "; FNfmt$(C64RND$(one$))     ' Expected: 80 7A 9D 63 EF (.978964086)

PRINT
PRINT "--- Degenerate case: RND(-8008 / 10371), then RND(1) x n ---"

num$ = C64FIN$("-8008")
den$ = C64FIN$("10371")

CALL C64DivRaw(num$, den$, e%, s%, hi&, lo&, g%)

seed$ = C64NormNoRoundPack$(e%, s%, hi&, lo&, g%)

PRINT "0: "; FNfmt$(C64RND$(seed$)); " (seed)"   ' 80 2A D3 AB C6 (.667292344)
PRINT "1: "; FNfmt$(C64RND$(one$))     ' Expected: 7E 2A D3 AB C6 (.166823086)
PRINT "2: "; FNfmt$(C64RND$(one$))     ' Expected: 7E 2A D3 AB C6 (.166823086)
PRINT "3: "; FNfmt$(C64RND$(one$))     ' Expected: 7E 2A D3 AB C6 (.166823086)

SUB Add40 (aHi&, aLo&, aG%, bHi&, bLo&, bG%, carryOut%)
sumG% = aG% + bG%
aG% = sumG% AND &HFF
sumLo& = aLo& + bLo& + CLNG(sumG% \ 256)
aLo& = sumLo& AND &HFFFF&
sumHi& = aHi& + bHi& + (sumLo& \ &H10000)
aHi& = sumHi& AND &HFFFF&
carryOut% = CINT(sumHi& \ &H10000)
END SUB

' ============================================================================
' FADDT ($B86A): Exact 40-bit integer emulation of C64 addition/subtraction
' ============================================================================
FUNCTION C64ADD$ (a$, b$)
CALL C64UnpackRaw(a$, eA%, sA%, aHi&, aLo&)
CALL C64UnpackRaw(b$, eF%, sF%, fHi&, fLo&)
aG% = 0: fG% = 0

IF eF% = 0 THEN C64ADD$ = a$: EXIT FUNCTION
IF eA% = 0 THEN C64ADD$ = b$: EXIT FUNCTION

' Align exponents ($B86E-$B8A3): shift smaller exponent's mantissa right
diff% = eA% - eF%
IF diff% > 0 THEN
  ' ARG exponent > FAC1 exponent: shift FAC1 right
  IF diff% > 40 THEN C64ADD$ = a$: EXIT FUNCTION
  CALL Shr40(fHi&, fLo&, fG%, diff%)
  eF% = eA%
ELSEIF diff% < 0 THEN
  ' FAC1 exponent > ARG exponent: shift ARG right
  diff% = -diff%
  IF diff% > 40 THEN C64ADD$ = b$: EXIT FUNCTION
  CALL Shr40(aHi&, aLo&, aG%, diff%)
  eA% = eF%
END IF

' Same signs ($B8A7) vs. Opposite signs ($B8D2)
IF sA% = sF% THEN
  resSign% = sF%
  CALL Add40(fHi&, fLo&, fG%, aHi&, aLo&, aG%, carry%)
  IF carry% THEN
    CALL Shr40(fHi&, fLo&, fG%, 1)
    fHi& = fHi& OR &H8000&
    eF% = eF% + 1
    IF eF% > 255 THEN ERROR 6
  END IF
ELSE
  ' Signs differ: C64 negates FAC1 (40-bit two's complement) and adds ARG
  resSign% = sA%
  CALL Neg40(fHi&, fLo&, fG%)
  CALL Add40(fHi&, fLo&, fG%, aHi&, aLo&, aG%, carry%)
  IF carry% = 0 THEN
    ' Result was negative relative to ARG: negate 40-bit sum and flip sign
    resSign% = resSign% XOR 1
    CALL Neg40(fHi&, fLo&, fG%)
  END IF
END IF

C64ADD$ = C64NormRoundPack$(eF%, resSign%, fHi&, fLo&, fG%)
END FUNCTION

' ============================================================================
' FADDT ($B86A): Add a packed 5-byte MBF value (FAC2) to an existing
' 40-bit FAC1, returning a normalized, unrounded 40-bit FAC1.
' ============================================================================
SUB C64AddToRaw (a$, e%, s%, hi&, lo&, g%)
CALL C64UnpackRaw(a$, eA%, sA%, aHi&, aLo&)
aG% = 0

' Adding zero leaves FAC1 unchanged.

IF eA% = 0 THEN EXIT SUB

' If FAC1 is zero, copy FAC2 into FAC1.

IF e% = 0 THEN
  e% = eA%
  s% = sA%
  hi& = aHi&
  lo& = aLo&
  g% = aG%
  EXIT SUB
END IF

' Align exponents, retaining the complete 40-bit mantissae.

diff% = eA% - e%

IF diff% > 0 THEN
  ' FAC2 has the larger exponent.
  ' Shift FAC1 right, including its existing guard byte.

  CALL Shr40(hi&, lo&, g%, diff%)
  e% = eA%
ELSEIF diff% < 0 THEN
  ' FAC1 has the larger exponent.
  ' Shift FAC2 right, extending into its guard byte.

  diff% = -diff%
  CALL Shr40(aHi&, aLo&, aG%, diff%)
END IF

IF s% = sA% THEN
  ' Same signs: add the magnitudes.

  CALL Add40(hi&, lo&, g%, aHi&, aLo&, aG%, carry%)

  IF carry% THEN
    CALL Shr40(hi&, lo&, g%, 1)
    hi& = hi& OR &H8000&
    e% = e% + 1
  END IF
ELSE
  ' Opposite signs: subtract the smaller magnitude from
  ' the larger magnitude, retaining the larger one's sign.
  ' Compare all 40 bits, including the guard bytes.

  facLarger% = 0

  IF hi& > aHi& THEN
    facLarger% = -1
  ELSEIF hi& = aHi& THEN
    IF lo& > aLo& THEN
      facLarger% = -1
    ELSEIF lo& = aLo& THEN
      IF g% >= aG% THEN facLarger% = -1
    END IF
  END IF

  IF facLarger% THEN
    ' FAC1 = FAC1 - FAC2; keep FAC1's sign.

    CALL Neg40(aHi&, aLo&, aG%)
    CALL Add40(hi&, lo&, g%, aHi&, aLo&, aG%, carry%)
  ELSE
    ' FAC1 = FAC2 - FAC1; adopt FAC2's sign.

    CALL Neg40(hi&, lo&, g%)
    CALL Add40(aHi&, aLo&, aG%, hi&, lo&, g%, carry%)

    hi& = aHi&
    lo& = aLo&
    g% = aG%
    s% = sA%
  END IF
END IF

' Handle complete cancellation.

IF hi& = 0 AND lo& = 0 AND g% = 0 THEN
  e% = 0: s% = 0
  EXIT SUB
END IF

' Normalize without rounding.

DO WHILE (hi& AND &H8000&) = 0
  CALL Shl40(hi&, lo&, g%)
  e% = e% - 1
LOOP

IF e% > 255 THEN ERROR 6

IF e% <= 0 THEN
  e% = 0: s% = 0
  hi& = 0: lo& = 0: g% = 0
END IF
END SUB

' ============================================================================
' Helper: Unsigned 5-byte MBF magnitude comparison (-1 if a < b, 0 if =, 1 if >)
' ============================================================================
FUNCTION C64CmpRaw% (a$, b$)
FOR i% = 1 TO 5
  ba% = ASC(MID$(a$, i%, 1))
  bb% = ASC(MID$(b$, i%, 1))
  IF i% = 2 THEN
    ba% = ba% OR &H80
    bb% = bb% OR &H80
  END IF
  IF ba% < bb% THEN C64CmpRaw% = -1: EXIT FUNCTION
  IF ba% > bb% THEN C64CmpRaw% = 1: EXIT FUNCTION
NEXT i%
C64CmpRaw% = 0
END FUNCTION

' ============================================================================
' FDIVT ($BB12): Exact 33-step restoring division ($BB45)
' ============================================================================
FUNCTION C64DIV$ (a$, b$)
CALL C64DivRaw(a$, b$, e%, s%, hi&, lo&, g%)
C64DIV$ = C64NormRoundPack$(e%, s%, hi&, lo&, g%)
END FUNCTION

SUB C64DivRaw (a$, b$, e%, s%, qHi&, qLo&, qG%)
CALL C64UnpackRaw(a$, eA%, sA%, aHi&, aLo&)
CALL C64UnpackRaw(b$, eF%, sF%, fHi&, fLo&)

IF eF% = 0 THEN ERROR 11    ' ?DIVISION BY ZERO ERROR
IF eA% = 0 THEN
  qHi& = 0
  qLo& = 0
  qG% = 0
  EXIT SUB
END IF

e% = (eA% - eF%) + 129   ' +128 bias + 1 for initial dividend alignment
s% = sA% XOR sF%

' 33-bit quotient (32 mantissa bits + 1 guard bit)
qHi& = 0: qLo& = 0: qG% = 0
remHi& = aHi&: remLo& = aLo&: remCarry% = 0

FOR stepIdx% = 0 TO 33
  ' Compare 34-bit remainder (remCarry%:remHi&:remLo&) >= divisor (0:fHi&:fLo&)
  canSub% = 0
  IF remCarry% > 0 THEN
    canSub% = -1
  ELSEIF remHi& > fHi& THEN
    canSub% = -1
  ELSEIF remHi& = fHi& AND remLo& >= fLo& THEN
    canSub% = -1
  END IF

    ' Shift quotient left by 1
  CALL Shl40(qHi&, qLo&, qG%)

  IF canSub% THEN
    ' Subtract divisor from remainder and set quotient LSB
    IF remLo& < fLo& THEN
      remLo& = (remLo& + &H10000) - fLo&
      remHi& = remHi& - 1
    ELSE
      remLo& = remLo& - fLo&
    END IF
    IF remHi& < fHi& THEN
      remHi& = (remHi& + &H10000) - fHi&
      remCarry% = 0
    ELSE
      remHi& = remHi& - fHi&
    END IF

    ' Set the newly shifted-in quotient bit (bit 6 of qG%)
    qG% = qG% OR &H40
  END IF

  ' Shift remainder left by 1 for next bit
  remCarry% = ((remHi& AND &H8000&) <> 0) AND 1
  remHi& = ((remHi& AND &H7FFF&) * 2&) OR ((remLo& AND &H8000&) \ &H8000&)
  remLo& = (remLo& AND &H7FFF&) * 2&
NEXT stepIdx%
END SUB

' ============================================================================
' C64FIN$: Emulates C64 BASIC V2 FIN ($BCF3) ASCII-to-FAC1 parser
' Input:  s$ - ASCII string to parse (leading spaces, +/-, digits, ., E)
' Output: 5-byte string matching FAC1 ($61=Exp, $62-$65=Mantissa with sign bit)
' ============================================================================
FUNCTION C64FIN$ (s$)
DIM p AS INTEGER          ' TXTPTR ($7A/$7B) index (1-based in QB)
DIM ch AS INTEGER         ' Current byte
DIM dotFlag AS INTEGER    ' $5D: -1 if '.' encountered, else 0
DIM decOffset AS INTEGER  ' $5E: Decimal place adjustment
DIM manSign AS INTEGER    ' $5F: -1 if mantissa negative, else 0
DIM expSign AS INTEGER    ' $60: -1 if exponent negative, else 0
DIM expVal AS INTEGER     ' $5C: Explicit exponent after 'E'
DIM fac AS DOUBLE         ' Accumulated unsigned mantissa (mirrors 32-bit + guard)

p = 1
dotFlag = 0
decOffset = 0
manSign = 0
expSign = 0
expVal = 0
fac = 0#

' --- $BCF3-$BD0A: Skip leading spaces & check initial sign ---
DO WHILE p <= LEN(s$)
  ch = ASC(MID$(s$, p, 1))
  IF ch <> 32 THEN EXIT DO
  p = p + 1
LOOP

IF p <= LEN(s$) THEN
  ch = ASC(MID$(s$, p, 1))
  ' Check for '-' (ASCII 45 or BASIC token $AA=170) or '+' (ASCII 43 or token $A9=169)
  IF ch = 45 OR ch = 170 THEN
    manSign = -1
    p = p + 1
  ELSEIF ch = 43 OR ch = 169 THEN
    p = p + 1
  END IF
END IF

' --- $BD0D-$BD66: Mantissa & Decimal Point Loop ---
DO WHILE p <= LEN(s$)
  ch = ASC(MID$(s$, p, 1))
  IF ch = 32 THEN
    ' C64 CHRGET ($0073) skips spaces anywhere inside a number!
    p = p + 1
  ELSEIF ch >= 48 AND ch <= 57 THEN
    ' Digit '0'-'9': FINLOG ($BD6A) -> FAC = FAC * 10 + digit
    fac = fac * 10# + CDBL(ch - 48)
    IF dotFlag THEN decOffset = decOffset - 1
    p = p + 1
  ELSEIF ch = 46 THEN
    ' Decimal point '.'
    IF dotFlag THEN EXIT DO   ' Second '.' terminates parsing
    dotFlag = -1
    p = p + 1
  ELSE
    EXIT DO
  END IF
LOOP

' --- Exponent ('E' = ASCII 69 or shifted 'E' = 197) ---
IF p <= LEN(s$) THEN
  ch = ASC(MID$(s$, p, 1))
  IF ch = 69 OR ch = 197 THEN
    p = p + 1
    ' Skip spaces after 'E'
    DO WHILE p <= LEN(s$)
      IF ASC(MID$(s$, p, 1)) <> 32 THEN EXIT DO
      p = p + 1
    LOOP
    ' Optional exponent sign
    IF p <= LEN(s$) THEN
      ch = ASC(MID$(s$, p, 1))
      IF ch = 45 OR ch = 170 THEN
        expSign = -1
        p = p + 1
      ELSEIF ch = 43 OR ch = 169 THEN
        p = p + 1
      END IF
    END IF
    ' Accumulate exponent digits ($BD91)
    DO WHILE p <= LEN(s$)
      ch = ASC(MID$(s$, p, 1))
      IF ch = 32 THEN
        p = p + 1
      ELSEIF ch >= 48 AND ch <= 57 THEN
        expVal = expVal * 10 + (ch - 48)
        IF expVal > 127 THEN expVal = 127
        p = p + 1
      ELSE
        EXIT DO
      END IF
    LOOP
  END IF
END IF

' --- $BD9E-$BDC1: Combine Exponents & Scale by Powers of 10 ---
IF expSign THEN expVal = -expVal
expVal = expVal + decOffset

IF fac = 0# THEN
  ' Zero is always 5 zero bytes ($00 $00 $00 $00 $00)
  C64FIN$ = STRING$(5, 0)
  EXIT FUNCTION
END IF

DO WHILE expVal > 0
  fac = fac * 10#
  expVal = expVal - 1
LOOP
DO WHILE expVal < 0
  fac = fac / 10#
  expVal = expVal + 1
LOOP

' --- Pack Double into 5-Byte C64 MBF Format ($61-$65) ---
' Format:
'   Byte 1 ($61): Exponent biased by +128 ($80). 0 means value = 0.0
'   Byte 2 ($62): Bit 7 = Sign (1=Neg, 0=Pos), Bits 6..0 = Mantissa bits 30..24
'   Byte 3 ($63): Mantissa bits 23..16
'   Byte 4 ($64): Mantissa bits 15..8
'   Byte 5 ($65): Mantissa bits 7..0 (rounded from bit 32)
DIM binExp AS INTEGER
DIM mant AS DOUBLE
DIM b1 AS INTEGER, b2 AS INTEGER, b3 AS INTEGER, b4 AS INTEGER, b5 AS INTEGER

binExp = 128

' Normalize mantissa into [0.5, 1.0)
DO WHILE fac >= 1#
  fac = fac / 2#
  binExp = binExp + 1
LOOP
DO WHILE fac < .5#
  fac = fac * 2#
  binExp = binExp - 1
LOOP

' Extract 32-bit mantissa + 1 rounding bit (33 bits total)
mant = fac * 4294967296#       ' Scale [0.5, 1.0) to [2^31, 2^32)
mant = INT(mant + .5#)         ' Round to nearest 32-bit integer (mirrors $BC1B ROUND)

' Handle rounding overflow (if mantissa rounded up to 2^32)
IF mant >= 4294967296# THEN
  mant = 2147483648#         ' 2^31
  binExp = binExp + 1
END IF

' Check C64 overflow / underflow bounds
IF binExp > 255 THEN ERROR 6   ' ?OVERFLOW ERROR
IF binExp <= 0 THEN
  C64FIN$ = STRING$(5, 0)
  EXIT FUNCTION
END IF

' Split 32-bit unsigned mantissa into 4 bytes (Big-Endian)
b1 = binExp
b2 = INT(mant / 16777216#)             ' Bits 31..24
mant = mant - CDBL(b2) * 16777216#
b3 = INT(mant / 65536#)                ' Bits 23..16
mant = mant - CDBL(b3) * 65536#
b4 = INT(mant / 256#)                  ' Bits 15..8
b5 = INT(mant - CDBL(b4) * 256#)       ' Bits 7..0

' Replace implicit leading '1' (bit 7 of b2) with sign bit
IF manSign THEN
  b2 = b2 OR &H80
ELSE
  b2 = b2 AND &H7F
END IF

C64FIN$ = CHR$(b1) + CHR$(b2) + CHR$(b3) + CHR$(b4) + CHR$(b5)
END FUNCTION

' ============================================================================
' C64FOUT$ ($BDDD): Exact C64 BASIC V2 Floating-Point-to-ASCII Formatter
' Input:  b$ - 5-byte C64 MBF string
' Output: Formatted string with leading space or '-', matching C64 STR$()
' ============================================================================
FUNCTION C64FOUT$ (b$)
CALL C64UnpackRaw(b$, expVal%, signBit%, mHi&, mLo&)

' Zero always formats as " 0" ($BDE9)
IF expVal% = 0 THEN
  C64FOUT$ = " 0"
  EXIT FUNCTION
END IF

' Leading character: "-" if negative, " " if positive ($BDDD-$BDED)
DIM outStr$, work$
IF signBit% THEN
  outStr$ = "-"
ELSE
  outStr$ = " "
END IF

' Work with positive magnitude (clear sign bit in byte 2)
work$ = LEFT$(b$, 1) + CHR$(ASC(MID$(b$, 2, 1)) AND &H7F) + MID$(b$, 3, 3)

' Exact C64 ROM constants:
'   10.0       ($BAE2): 84 20 00 00 00
'   0.5        ($B9BC): 80 00 00 00 00
'   99999999.9 ($BF11): 9B 3E BC 1F FD
'   999999999.9($BF16): 9E 6E 6B 27 FD
DIM ten$, half$, min9$, max9$
ten$ = CHR$(&H84) + CHR$(&H20) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0)
half$ = CHR$(&H80) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0) + CHR$(&H0)
min9$ = CHR$(&H9B) + CHR$(&H3E) + CHR$(&HBC) + CHR$(&H1F) + CHR$(&HFD)
max9$ = CHR$(&H9E) + CHR$(&H6E) + CHR$(&H6B) + CHR$(&H27) + CHR$(&HFD)

' Scale work$ into [99999999.9, 999999999.9] and track decimal exponent ($5D)
DIM decExp%, dotPos%
decExp% = 0

IF C64CmpRaw%(work$, min9$) < 0 THEN
  DO WHILE C64CmpRaw%(work$, min9$) < 0
    work$ = C64MUL$(work$, ten$)
    decExp% = decExp% - 1
  LOOP
END IF

DO WHILE C64CmpRaw%(work$, max9$) > 0
  work$ = C64DIV$(work$, ten$)
  decExp% = decExp% + 1
LOOP

' Add 0.5 ($BE35) for decimal rounding and check upper boundary again
work$ = C64ADD$(work$, half$)
IF C64CmpRaw%(work$, max9$) > 0 THEN
  work$ = C64DIV$(work$, ten$)
  decExp% = decExp% + 1
END IF

' Extract 32-bit integer value of scaled mantissa (0 .. 999,999,999)
CALL C64Int32(work$, valHi&, valLo&)

' Convert 32-bit unsigned integer to 9 ASCII digits using ROM table ($BF1C)
DIM p10Hi&(1 TO 9), p10Lo&(1 TO 9)
p10Hi&(1) = &H5F5&:  p10Lo&(1) = &HE100&  ' 100,000,000
p10Hi&(2) = &H98&:   p10Lo&(2) = &H9680&  '  10,000,000
p10Hi&(3) = &HF&:    p10Lo&(3) = &H4240&  '   1,000,000
p10Hi&(4) = &H1&:    p10Lo&(4) = &H86A0&  '     100,000
p10Hi&(5) = &H0&:    p10Lo&(5) = &H2710&  '      10,000
p10Hi&(6) = &H0&:    p10Lo&(6) = &H3E8&   '       1,000
p10Hi&(7) = &H0&:    p10Lo&(7) = &H64&    '         100
p10Hi&(8) = &H0&:    p10Lo&(8) = &HA&     '          10
p10Hi&(9) = &H0&:    p10Lo&(9) = &H1&     '           1

digits$ = ""
FOR i% = 1 TO 9
  d% = 0
  DO WHILE (valHi& > p10Hi&(i%)) OR (valHi& = p10Hi&(i%) AND valLo& >= p10Lo&(i%))
    IF valLo& < p10Lo&(i%) THEN
      valLo& = (valLo& + &H10000) - p10Lo&(i%)
      valHi& = valHi& - 1
    ELSE
      valLo& = valLo& - p10Lo&(i%)
    END IF
    valHi& = valHi& - p10Hi&(i%)
    d% = d% + 1
  LOOP
  digits$ = digits$ + CHR$(48 + d%)
NEXT i%

' Strip trailing zeros from the 9 digits (keep at least 1 digit)
DO WHILE LEN(digits$) > 1 AND RIGHT$(digits$, 1) = "0"
  digits$ = LEFT$(digits$, LEN(digits$) - 1)
LOOP

' Determine fixed-point vs. scientific notation ($BE55)
' Fixed point applies when total integer digits (9 + decExp%) is in [-1 .. 9]
' (i.e. values from 0.01 up to 999,999,999)
intDigits% = 9 + decExp%

IF intDigits% >= -1 AND intDigits% <= 9 THEN
  IF intDigits% <= 0 THEN
    ' Fractional number < 1 (e.g., 0.01 to 0.999999999 -> ".01" or ".5")
    outStr$ = outStr$ + "." + STRING$(-intDigits%, "0") + digits$
  ELSEIF intDigits% >= LEN(digits$) THEN
    ' Whole number with trailing zeros (e.g., 100 -> " 100")
    outStr$ = outStr$ + digits$ + STRING$(intDigits% - LEN(digits$), "0")
  ELSE
    ' Mixed integer and fraction (e.g., 3.14159265 -> " 3.14159265")
    outStr$ = outStr$ + LEFT$(digits$, intDigits%) + "." + MID$(digits$, intDigits% + 1)
  END IF
ELSE
  ' Scientific notation: 1 digit before '.', rest after, plus E+XX / E-XX
  sciExp% = intDigits% - 1
  IF LEN(digits$) > 1 THEN
    outStr$ = outStr$ + LEFT$(digits$, 1) + "." + MID$(digits$, 2)
  ELSE
    outStr$ = outStr$ + digits$
  END IF

  IF sciExp% >= 0 THEN
    outStr$ = outStr$ + "E+"
  ELSE
    outStr$ = outStr$ + "E-"
    sciExp% = -sciExp%
  END IF

  IF sciExp% < 10 THEN
    outStr$ = outStr$ + "0" + LTRIM$(STR$(sciExp%))
  ELSE
    outStr$ = outStr$ + LTRIM$(STR$(sciExp%))
  END IF
END IF

C64FOUT$ = outStr$
END FUNCTION

' ============================================================================
' Helper: Truncate positive MBF number (with exp <= 160) to 32-bit unsigned int
' ============================================================================
SUB C64Int32 (b$, mHi&, mLo&)
CALL C64UnpackRaw(b$, expVal%, signBit%, mHi&, mLo&)
IF expVal% <= 128 THEN
  mHi& = 0
  mLo& = 0
ELSE
  shiftRight% = 160 - expVal%
  g% = 0
  IF shiftRight% > 0 THEN CALL Shr40(mHi&, mLo&, g%, shiftRight%)
END IF
END SUB

' ============================================================================
' FMULTT ($BA2B): Exact 32x32 -> 40-bit shift-and-add multiplication ($BA59)
' ============================================================================
FUNCTION C64MUL$ (a$, b$)
CALL C64UnpackRaw(a$, eA%, sA%, aHi&, aLo&)
CALL C64UnpackRaw(b$, eF%, sF%, fHi&, fLo&)

IF eA% = 0 OR eF% = 0 THEN
  C64MUL$ = STRING$(5, 0)
  EXIT FUNCTION
END IF

resExp% = (eA% + eF%) - 128
resSign% = sA% XOR sF%

' Accumulator ($26-$2A / $62-$66): 32-bit product + 8-bit guard ($70)
pHi& = 0: pLo& = 0: pG% = 0

' Process multiplier (FAC1: fLo& bits 0..15, then fHi& bits 0..15) LSB to MSB
FOR bitIdx% = 0 TO 31
  IF bitIdx% < 16 THEN
    curWord& = fLo&
    mask& = 2& ^ bitIdx%
  ELSE
    curWord& = fHi&
    mask& = 2& ^ (bitIdx% - 16)
  END IF

  IF (curWord& AND mask&) <> 0 THEN
    CALL Add40(pHi&, pLo&, pG%, aHi&, aLo&, 0, carry%)
  ELSE
    carry% = 0
  END IF

  ' Shift 40-bit product right by 1, shifting carry into bit 31 ($BA7E)
  CALL Shr40(pHi&, pLo&, pG%, 1)
  IF carry% THEN pHi& = pHi& OR &H8000&
NEXT bitIdx%

C64MUL$ = C64NormRoundPack$(resExp%, resSign%, pHi&, pLo&, pG%)
END FUNCTION

' ============================================================================
' FMULTT ($BA2B): Multiply two packed 5-byte MBF values, returning
' a normalized, unrounded 40-bit FAC1.
'
' a$ represents FAC2; b$ represents FAC1.
' ============================================================================
SUB C64MulRaw (a$, b$, e%, s%, hi&, lo&, g%)
CALL C64UnpackRaw(a$, eA%, sA%, aHi&, aLo&)
CALL C64UnpackRaw(b$, eF%, sF%, fHi&, fLo&)

IF eA% = 0 OR eF% = 0 THEN
  e% = 0: s% = 0
  hi& = 0: lo& = 0: g% = 0
  EXIT SUB
END IF

e% = eA% + eF% - 128
s% = sA% XOR sF%

hi& = 0: lo& = 0: g% = 0
zeroG% = 0

' Process FAC1 mantissa bits from least to most significant.
' FAC1's initial guard byte is zero because b$ was unpacked.

FOR bitIdx% = 0 TO 31
  IF bitIdx% < 16 THEN
    curWord& = fLo&
    mask& = 2& ^ bitIdx%
  ELSE
    curWord& = fHi&
    mask& = 2& ^ (bitIdx% - 16)
  END IF

  IF (curWord& AND mask&) <> 0 THEN
    CALL Add40(hi&, lo&, g%, aHi&, aLo&, zeroG%, carry%)
  ELSE
    carry% = 0
  END IF

  CALL Shr40(hi&, lo&, g%, 1)
  IF carry% THEN hi& = hi& OR &H8000&
NEXT bitIdx%

' $BB8F -> $B8D7: Normalize without rounding.

DO WHILE (hi& AND &H8000&) = 0
  CALL Shl40(hi&, lo&, g%)
  e% = e% - 1
LOOP

IF e% > 255 THEN ERROR 6

IF e% <= 0 THEN
  e% = 0: s% = 0
  hi& = 0: lo& = 0: g% = 0
END IF
END SUB

' ============================================================================
' NORMAL ($B8D7) + Pack ($E0F6) WITHOUT ROUND ($BC1B)
' ============================================================================
FUNCTION C64NormNoRoundPack$ (expVal%, signBit%, mHi&, mLo&, guard%)
IF mHi& = 0 AND mLo& = 0 AND guard% = 0 THEN
  C64NormNoRoundPack$ = STRING$(5, 0)
ELSE
  DO WHILE (mHi& AND &H8000&) = 0
    CALL Shl40(mHi&, mLo&, guard%)
    expVal% = expVal% - 1
  LOOP

  IF expVal% > 255 THEN ERROR 6

  IF expVal% <= 0 THEN
    C64NormNoRoundPack$ = STRING$(5, 0)
  ELSE
    b2% = (mHi& \ 256&) AND &HFF
    b3% = mHi& AND &HFF
    b4% = (mLo& \ 256&) AND &HFF
    b5% = mLo& AND &HFF

    IF signBit% THEN b2% = b2% OR &H80 ELSE b2% = b2% AND &H7F
    C64NormNoRoundPack$ = CHR$(expVal%) + CHR$(b2%) + CHR$(b3%) + CHR$(b4%) + CHR$(b5%)
  END IF
END IF
END FUNCTION

' ============================================================================
' NORMAL ($B8FE) + ROUND ($BC1B) + Pack into 5-byte MBF
' ============================================================================
FUNCTION C64NormRoundPack$ (expVal%, signBit%, mHi&, mLo&, guard%)
IF mHi& = 0 AND mLo& = 0 AND guard% = 0 THEN
  C64NormRoundPack$ = STRING$(5, 0)
  EXIT FUNCTION
END IF

' NORMAL ($B8FE): Shift 40-bit mantissa left until bit 31 (mHi& bit 15) = 1
DO WHILE (mHi& AND &H8000&) = 0
  CALL Shl40(mHi&, mLo&, guard%)
  expVal% = expVal% - 1
LOOP

' ROUND ($BC1B): If guard byte ($70) >= $80, increment 32-bit mantissa by 1
IF (guard% AND &H80) <> 0 THEN
  mLo& = mLo& + 1
  IF mLo& >= &H10000 THEN
    mLo& = 0
    mHi& = mHi& + 1
    IF mHi& >= &H10000 THEN
      ' Mantissa overflowed 32 bits -> set MSB and increment exponent
      mHi& = &H8000&
      expVal% = expVal% + 1
    END IF
  END IF
END IF

IF expVal% > 255 THEN ERROR 6   ' ?OVERFLOW ERROR
IF expVal% <= 0 THEN
  C64NormRoundPack$ = STRING$(5, 0)
  EXIT FUNCTION
END IF

b2% = (mHi& \ 256&) AND &HFF
b3% = mHi& AND &HFF
b4% = (mLo& \ 256&) AND &HFF
b5% = mLo& AND &HFF
IF signBit% THEN b2% = b2% OR &H80 ELSE b2% = b2% AND &H7F
C64NormRoundPack$ = CHR$(expVal%) + CHR$(b2%) + CHR$(b3%) + CHR$(b4%) + CHR$(b5%)
END FUNCTION

' ============================================================================
' C64RND$ ($E097): 100% Instruction-Exact C64 BASIC V2 RND()
' Matches ROM $E097-$E0F8 (calls $B8D7 NORMAL without $BC1B ROUND)
' ============================================================================
FUNCTION C64RND$ (n$)
STATIC initialized%, rndx$

IF initialized% = 0 THEN
  ' C64 Cold-Start Seed ($E3BA -> $8B-$8F)
  rndx$ = CHR$(&H80) + CHR$(&H4F) + CHR$(&HC7) + CHR$(&H52) + CHR$(&H58)
  initialized% = -1
END IF

rndMul$ = CHR$(&H98) + CHR$(&H35) + CHR$(&H44) + CHR$(&H7A) + CHR$(&H0)
rndAdd$ = CHR$(&H68) + CHR$(&H28) + CHR$(&HB1) + CHR$(&H46) + CHR$(&H0)

CALL C64UnpackRaw(n$, expVal%, signBit%, mHi&, mLo&)

IF expVal% = 0 THEN
  ' Case n = 0 ($E09E): Read VIA/CIA Timers into $62-$65
  tTicks& = CLNG(TIMER * 1000#) AND &H7FFFFFFF
  lo16& = tTicks& AND &HFFFF&
  hi16& = (tTicks& \ &H10000) AND &H7FFF&
  guard% = 0
  rndx$ = C64NormNoRoundPack$(&H80, 0, hi16&, lo16&, guard%)
  C64RND$ = rndx$
  EXIT FUNCTION
ELSEIF signBit% = 1 THEN
  ' Case n < 0 ($E09A: BMI $E0D3): Jump directly to byte-swap
  work$ = n$
ELSE
  ' Case n > 0 ($E0BE-$E0D0): FAC1 = RNDX * 11879546.0 + 3.92767775E-08
  ' Multiply and add without intermediate rounding.

  CALL C64MulRaw(rndMul$, rndx$, e%, s%, hi&, lo&, g%)
  CALL C64AddToRaw(rndAdd$, e%, s%, hi&, lo&, g%)

  ' Safe to discard the guard byte here: the ROM will
  ' overwrite it with the exponent after swapping bytes.

  work$ = C64NormNoRoundPack$(e%, s%, hi&, lo&, g%)
END IF

' $E0D3-$E0E1: Swap ($62 <-> $65) and ($63 <-> $64)
oldExp% = ASC(MID$(work$, 1, 1))
b2% = ASC(MID$(work$, 2, 1)) OR &H80
b3% = ASC(MID$(work$, 3, 1))
b4% = ASC(MID$(work$, 4, 1))
b5% = ASC(MID$(work$, 5, 1))

swappedHi& = CLNG(b5%) * 256& + CLNG(b4%)
swappedLo& = CLNG(b3%) * 256& + CLNG(b2%)

' $E0E3-$E0F8: Clear sign ($66=0), $70 = old $61, $61 = $80, JSR $B8D7 (NORMAL only)
guard% = oldExp%
rndx$ = C64NormRoundPack$(&H80, 0, swappedHi&, swappedLo&, guard%)
C64RND$ = rndx$
END FUNCTION

' ============================================================================
' FSUBT ($B853): ARG - FAC1 (a$ - b$)
' ============================================================================
FUNCTION C64SUB$ (a$, b$)
IF ASC(LEFT$(b$, 1)) = 0 THEN
  C64SUB$ = a$
ELSE
  ' Flip sign bit of FAC1 ($66) and fall into FADDT ($B86A)
  bNeg$ = LEFT$(b$, 1) + CHR$(ASC(MID$(b$, 2, 1)) XOR &H80) + MID$(b$, 3, 3)
  C64SUB$ = C64ADD$(a$, bNeg$)
END IF
END FUNCTION

' ============================================================================
' Unpack 5-byte MBF into exponent, sign, and two unsigned 16-bit halves (mHi:mLo)
' ============================================================================
SUB C64UnpackRaw (b$, expVal%, signBit%, mHi&, mLo&)
expVal% = ASC(MID$(b$, 1, 1))
IF expVal% = 0 THEN
  signBit% = 0: mHi& = 0: mLo& = 0
  EXIT SUB
END IF

DIM b2%, b3%, b4%, b5%
b2% = ASC(MID$(b$, 2, 1))
b3% = ASC(MID$(b$, 3, 1))
b4% = ASC(MID$(b$, 4, 1))
b5% = ASC(MID$(b$, 5, 1))

IF (b2% AND &H80) <> 0 THEN signBit% = 1 ELSE signBit% = 0
b2% = b2% OR &H80   ' Restore implicit leading '1' bit

mHi& = CLNG(b2%) * 256& + CLNG(b3%)
mLo& = CLNG(b4%) * 256& + CLNG(b5%)
END SUB

FUNCTION Hex5$ (b$)
out$ = "               "
FOR i% = 1 TO 5
  h$ = HEX$(ASC(MID$(b$, i%, 1)))
  IF LEN(h$) = 1 THEN h$ = "0" + h$
  MID$(out$, i% * 3 - 2, 2) = h$
NEXT i%
Hex5$ = out$
END FUNCTION

SUB Neg40 (mHi&, mLo&, guard%)
' Two's complement negate 40-bit value (mirrors $B947)
guard% = (guard% XOR &HFF) + 1
mLo& = (mLo& XOR &HFFFF&) + (guard% \ 256)
guard% = guard% AND &HFF
mHi& = (mHi& XOR &HFFFF&) + (mLo& \ &H10000)
mLo& = mLo& AND &HFFFF&
mHi& = mHi& AND &HFFFF&
END SUB

SUB Shl40 (mHi&, mLo&, guard%)
cG& = (guard% AND &H80) \ &H80
cLo& = (mLo& AND &H8000&) \ &H8000&
guard% = (guard% AND &H7F) * 2
mLo& = ((mLo& AND &H7FFF&) * 2&) OR cG&
mHi& = ((mHi& AND &H7FFF&) * 2&) OR cLo&
END SUB

' ============================================================================
' 40-Bit Low-Level Bitwise Helpers (mHi& : 16b, mLo& : 16b, guard% : 8b)
' ============================================================================
SUB Shr40 (mHi&, mLo&, guard%, shiftCount%)
FOR i% = 1 TO shiftCount%
  c1& = mHi& AND 1&
  c2& = mLo& AND 1&
  mHi& = mHi& \ 2&
  mLo& = (mLo& \ 2&) OR (c1& * &H8000&)
  guard% = (guard% \ 2) OR (CINT(c2&) * &H80)
NEXT i%
END SUB
