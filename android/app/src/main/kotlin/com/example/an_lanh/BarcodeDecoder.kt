package com.example.an_lanh

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import kotlin.math.abs
import kotlin.math.max

object BarcodeDecoder {
	private val L_PATTERNS = arrayOf(
		intArrayOf(3, 2, 1, 1),
		intArrayOf(2, 2, 2, 1),
		intArrayOf(2, 1, 2, 2),
		intArrayOf(1, 4, 1, 1),
		intArrayOf(1, 1, 3, 2),
		intArrayOf(1, 2, 3, 1),
		intArrayOf(1, 1, 1, 4),
		intArrayOf(1, 3, 1, 2),
		intArrayOf(1, 2, 1, 3),
		intArrayOf(3, 1, 1, 2)
	)

	private val G_PATTERNS = arrayOf(
		intArrayOf(1, 1, 2, 3),
		intArrayOf(1, 2, 2, 2),
		intArrayOf(2, 2, 1, 2),
		intArrayOf(1, 1, 4, 1),
		intArrayOf(2, 3, 1, 1),
		intArrayOf(1, 3, 2, 1),
		intArrayOf(4, 1, 1, 1),
		intArrayOf(2, 1, 3, 1),
		intArrayOf(3, 1, 2, 1),
		intArrayOf(2, 1, 1, 3)
	)

	private val FIRST_DIGIT_BY_PARITY = mapOf(
		"LLLLLL" to 0,
		"LLGLGG" to 1,
		"LLGGLG" to 2,
		"LLGGGL" to 3,
		"LGLLGG" to 4,
		"LGGLLG" to 5,
		"LGGGLL" to 6,
		"LGLGLG" to 7,
		"LGLGGL" to 8,
		"LGGLGL" to 9
	)

	fun decodeFromYPlane(
		yData: ByteArray,
		width: Int,
		height: Int,
		rowStride: Int
	): String? {
		if (width < 120 || height < 120) return null
		val counts = HashMap<String, Int>()

		// Scan vertical columns across center band (natural alignment when sensorOrientation == 90/270)
		val colStart = (width * 0.22).toInt()
		val colEnd = (width * 0.78).toInt()
		val colStep = ((colEnd - colStart) / 22).coerceAtLeast(1)
		val rowMin = (height * 0.08).toInt()
		val rowMax = (height * 0.92).toInt()
		val colBuf = IntArray(rowMax - rowMin)
		var x = colStart
		while (x < colEnd) {
			for (i in colBuf.indices) {
				val idx = (rowMin + i) * rowStride + x
				colBuf[i] = if (idx < yData.size) (yData[idx].toInt() and 0xFF) else 128
			}
			val code = decodeLineBothWays(colBuf)
			if (code != null) {
				val next = (counts[code] ?: 0) + 1
				if (next >= 2) return code
				counts[code] = next
			}
			x += colStep
		}

		// Also scan horizontal rows across center band (handles rotated phone / landscape barcodes)
		val rowStart = (height * 0.22).toInt()
		val rowEnd = (height * 0.78).toInt()
		val rowStep = ((rowEnd - rowStart) / 22).coerceAtLeast(1)
		val colMin = (width * 0.08).toInt()
		val colMax = (width * 0.92).toInt()
		val rowBuf = IntArray(colMax - colMin)
		var y = rowStart
		while (y < rowEnd) {
			val base = y * rowStride
			for (i in rowBuf.indices) {
				val idx = base + colMin + i
				rowBuf[i] = if (idx < yData.size) (yData[idx].toInt() and 0xFF) else 128
			}
			val code = decodeLineBothWays(rowBuf)
			if (code != null) {
				val next = (counts[code] ?: 0) + 1
				if (next >= 2) return code
				counts[code] = next
			}
			y += rowStep
		}

		return null
	}

	fun decodeFromImageFile(imagePath: String): String? {
		val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
		BitmapFactory.decodeFile(imagePath, bounds)
		val srcW = bounds.outWidth
		val srcH = bounds.outHeight
		if (srcW <= 0 || srcH <= 0) return null

		var sample = 1
		while (max(srcW, srcH) / sample > 2200) {
			sample *= 2
		}
		val opts = BitmapFactory.Options().apply {
			inSampleSize = sample
			inPreferredConfig = Bitmap.Config.ARGB_8888
		}
		val bmp = BitmapFactory.decodeFile(imagePath, opts) ?: return null
		return try {
			decodeFromBitmap(bmp)
		} finally {
			bmp.recycle()
		}
	}

	fun decodeFromBitmap(bitmap: Bitmap): String? {
		val w = bitmap.width
		val h = bitmap.height
		if (w < 120 || h < 120) return null
		val pixels = IntArray(w * h)
		bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
		val yData = ByteArray(w * h)
		for (i in pixels.indices) {
			val p = pixels[i]
			val r = (p shr 16) and 0xFF
			val g = (p shr 8) and 0xFF
			val b = p and 0xFF
			yData[i] = ((299 * r + 587 * g + 114 * b) / 1000).toByte()
		}
		return decodeFromGrayscaleDense(yData, w, h)
	}

	private fun decodeFromGrayscaleDense(
		yData: ByteArray,
		width: Int,
		height: Int
	): String? {
		val counts = HashMap<String, Int>()
		var firstMatch: String? = null

		val rowStart = (height * 0.05).toInt()
		val rowEnd = (height * 0.95).toInt()
		val rowStep = ((rowEnd - rowStart) / 42).coerceAtLeast(1)
		val rowBuf = IntArray(width)
		var y = rowStart
		while (y < rowEnd) {
			val base = y * width
			for (x in 0 until width) {
				rowBuf[x] = yData[base + x].toInt() and 0xFF
			}
			val code = decodeLineBothWays(rowBuf)
			if (code != null) {
				if (firstMatch == null) firstMatch = code
				val next = (counts[code] ?: 0) + 1
				if (next >= 2) return code
				counts[code] = next
			}
			y += rowStep
		}

		val colStart = (width * 0.05).toInt()
		val colEnd = (width * 0.95).toInt()
		val colStep = ((colEnd - colStart) / 42).coerceAtLeast(1)
		val colBuf = IntArray(height)
		var x = colStart
		while (x < colEnd) {
			for (row in 0 until height) {
				colBuf[row] = yData[row * width + x].toInt() and 0xFF
			}
			val code = decodeLineBothWays(colBuf)
			if (code != null) {
				if (firstMatch == null) firstMatch = code
				val next = (counts[code] ?: 0) + 1
				if (next >= 2) return code
				counts[code] = next
			}
			x += colStep
		}

		if (firstMatch != null) return firstMatch

		// Tilted fallback (+/- 18 deg diagonals across horizontal & vertical center bands)
		val slopes = floatArrayOf(-0.32f, 0.32f)
		for (slope in slopes) {
			for (frac in intArrayOf(30, 40, 50, 60, 70)) {
				val yCenter = (height * frac) / 100
				val diagH = IntArray(width)
				for (cx in 0 until width) {
					val cy = (yCenter + ((cx - width / 2) * slope).toInt()).coerceIn(0, height - 1)
					diagH[cx] = yData[cy * width + cx].toInt() and 0xFF
				}
				decodeLineBothWays(diagH)?.let { return it }

				val xCenter = (width * frac) / 100
				val diagV = IntArray(height)
				for (ry in 0 until height) {
					val rx = (xCenter + ((ry - height / 2) * slope).toInt()).coerceIn(0, width - 1)
					diagV[ry] = yData[ry * width + rx].toInt() and 0xFF
				}
				decodeLineBothWays(diagV)?.let { return it }
			}
		}

		return null
	}

	private fun decodeLineBothWays(line: IntArray): String? {
		return decodeScanline(line) ?: decodeScanline(line.reversedArray())
	}

	private fun decodeScanline(line: IntArray): String? {
		val n = line.size
		if (n < 95) return null

		// O(n) sliding window min/max scaled to scanline width so close-up wide bars stay intact
		val binary = BooleanArray(n)
		val halfWin = (n / 12).coerceAtLeast(32)
		val minWin = IntArray(n)
		val maxWin = IntArray(n)
		computeSlidingMinMax(line, halfWin, minWin, maxWin)
		for (i in 0 until n) {
			val minV = minWin[i]
			val maxV = maxWin[i]
			val contrast = maxV - minV
			if (contrast < 22) {
				binary[i] = false
			} else {
				val thresh = minV + (contrast * 0.48f)
				binary[i] = line[i] < thresh // true = dark bar
			}
		}

		// Run-length encode (alternating white/black starting from first white->black transition)
		val runs = ArrayList<Int>(160)
		val isDarkRun = ArrayList<Boolean>(160)
		var curVal = binary[0]
		var curLen = 1
		for (i in 1 until n) {
			if (binary[i] == curVal) {
				curLen++
			} else {
				runs.add(curLen)
				isDarkRun.add(curVal)
				curVal = binary[i]
				curLen = 1
			}
		}
		runs.add(curLen)
		isDarkRun.add(curVal)

		if (runs.size < 33) return null

		// Try start guard (black, white, black) at each dark run
		for (startIdx in 1 until runs.size - 31) {
			if (!isDarkRun[startIdx]) continue
			val quietBefore = runs[startIdx - 1]
			val b0 = runs[startIdx]
			val w1 = runs[startIdx + 1]
			val b2 = runs[startIdx + 2]
			val unit = (b0 + w1 + b2) / 3.0f
			if (unit < 1.0f) continue
			if (quietBefore < unit * 2.5f) continue
			if (!approxEqual(b0, unit, 0.55f) ||
				!approxEqual(w1, unit, 0.55f) ||
				!approxEqual(b2, unit, 0.55f)
			) {
				continue
			}

			// Try EAN-13 (59 runs from start guard to end guard)
			if (startIdx + 58 < runs.size) {
				val ean13 = tryDecodeEan13(runs, startIdx)
				if (ean13 != null) return ean13
			}
			// Try EAN-8 (43 runs from start guard to end guard)
			if (startIdx + 42 < runs.size) {
				val ean8 = tryDecodeEan8(runs, startIdx)
				if (ean8 != null) return ean8
			}
		}
		return null
	}

	private fun tryDecodeEan13(runs: List<Int>, startIdx: Int): String? {
		val parity = StringBuilder(6)
		val digits = IntArray(12)
		var pos = startIdx + 3
		var unitSum = (runs[startIdx] + runs[startIdx + 1] + runs[startIdx + 2]).toFloat()
		var moduleTotal = 3

		// 6 left digits (each 4 runs = 7 modules: W B W B)
		for (i in 0 until 6) {
			val r0 = runs[pos]
			val r1 = runs[pos + 1]
			val r2 = runs[pos + 2]
			val r3 = runs[pos + 3]
			val total = r0 + r1 + r2 + r3
			val unit = total / 7.0f
			val expectedUnit = unitSum / moduleTotal
			if (abs(unit - expectedUnit) > expectedUnit * 0.45f) return null

			val match = matchLeftDigit(r0, r1, r2, r3, total) ?: return null
			digits[i] = match.first
			parity.append(match.second)
			unitSum += total
			moduleTotal += 7
			pos += 4
		}

		val firstDigit = FIRST_DIGIT_BY_PARITY[parity.toString()] ?: return null

		// Center guard (5 runs = 5 modules: W B W B W)
		val avgUnit = unitSum / moduleTotal
		for (k in 0 until 5) {
			if (!approxEqual(runs[pos + k], avgUnit, 0.6f)) return null
		}
		unitSum += (runs[pos] + runs[pos + 1] + runs[pos + 2] + runs[pos + 3] + runs[pos + 4])
		moduleTotal += 5
		pos += 5

		// 6 right digits (each 4 runs = 7 modules: B W B W, same widths as L_PATTERNS)
		for (i in 6 until 12) {
			val r0 = runs[pos]
			val r1 = runs[pos + 1]
			val r2 = runs[pos + 2]
			val r3 = runs[pos + 3]
			val total = r0 + r1 + r2 + r3
			val unit = total / 7.0f
			val expectedUnit = unitSum / moduleTotal
			if (abs(unit - expectedUnit) > expectedUnit * 0.45f) return null

			val d = matchPattern(r0, r1, r2, r3, total, L_PATTERNS) ?: return null
			digits[i] = d
			unitSum += total
			moduleTotal += 7
			pos += 4
		}

		// End guard (3 runs: B W B)
		val endUnit = unitSum / moduleTotal
		if (!approxEqual(runs[pos], endUnit, 0.6f) ||
			!approxEqual(runs[pos + 1], endUnit, 0.6f) ||
			!approxEqual(runs[pos + 2], endUnit, 0.6f)
		) {
			return null
		}
		if (pos + 3 < runs.size && runs[pos + 3] < endUnit * 2.5f) return null

		val allDigits = IntArray(13)
		allDigits[0] = firstDigit
		for (i in 0 until 12) allDigits[i + 1] = digits[i]

		if (!verifyChecksum(allDigits)) return null
		return allDigits.joinToString("")
	}

	private fun tryDecodeEan8(runs: List<Int>, startIdx: Int): String? {
		val digits = IntArray(8)
		var pos = startIdx + 3
		var unitSum = (runs[startIdx] + runs[startIdx + 1] + runs[startIdx + 2]).toFloat()
		var moduleTotal = 3

		for (i in 0 until 4) {
			val r0 = runs[pos]
			val r1 = runs[pos + 1]
			val r2 = runs[pos + 2]
			val r3 = runs[pos + 3]
			val total = r0 + r1 + r2 + r3
			val expectedUnit = unitSum / moduleTotal
			if (abs((total / 7.0f) - expectedUnit) > expectedUnit * 0.45f) return null

			val d = matchPattern(r0, r1, r2, r3, total, L_PATTERNS) ?: return null
			digits[i] = d
			unitSum += total
			moduleTotal += 7
			pos += 4
		}

		val avgUnit = unitSum / moduleTotal
		for (k in 0 until 5) {
			if (!approxEqual(runs[pos + k], avgUnit, 0.6f)) return null
		}
		unitSum += (runs[pos] + runs[pos + 1] + runs[pos + 2] + runs[pos + 3] + runs[pos + 4])
		moduleTotal += 5
		pos += 5

		for (i in 4 until 8) {
			val r0 = runs[pos]
			val r1 = runs[pos + 1]
			val r2 = runs[pos + 2]
			val r3 = runs[pos + 3]
			val total = r0 + r1 + r2 + r3
			val expectedUnit = unitSum / moduleTotal
			if (abs((total / 7.0f) - expectedUnit) > expectedUnit * 0.45f) return null

			val d = matchPattern(r0, r1, r2, r3, total, L_PATTERNS) ?: return null
			digits[i] = d
			unitSum += total
			moduleTotal += 7
			pos += 4
		}

		val endUnit = unitSum / moduleTotal
		if (!approxEqual(runs[pos], endUnit, 0.6f) ||
			!approxEqual(runs[pos + 1], endUnit, 0.6f) ||
			!approxEqual(runs[pos + 2], endUnit, 0.6f)
		) {
			return null
		}
		if (pos + 3 < runs.size && runs[pos + 3] < endUnit * 2.5f) return null

		if (!verifyChecksum(digits)) return null
		return digits.joinToString("")
	}

	private fun computeSlidingMinMax(
		line: IntArray,
		halfWin: Int,
		minOut: IntArray,
		maxOut: IntArray
	) {
		val n = line.size
		val minQ = IntArray(n)
		val maxQ = IntArray(n)
		var minHead = 0
		var minTail = 0
		var maxHead = 0
		var maxTail = 0

		for (j in 0 until n + halfWin) {
			if (j < n) {
				val valJ = line[j]
				while (minTail > minHead && line[minQ[minTail - 1]] >= valJ) {
					minTail--
				}
				minQ[minTail++] = j

				while (maxTail > maxHead && line[maxQ[maxTail - 1]] <= valJ) {
					maxTail--
				}
				maxQ[maxTail++] = j
			}

			val center = j - halfWin
			if (center >= 0) {
				val leftBound = center - halfWin
				while (minHead < minTail && minQ[minHead] < leftBound) {
					minHead++
				}
				while (maxHead < maxTail && maxQ[maxHead] < leftBound) {
					maxHead++
				}
				minOut[center] = line[minQ[minHead]]
				maxOut[center] = line[maxQ[maxHead]]
			}
		}
	}

	private fun matchLeftDigit(
		r0: Int,
		r1: Int,
		r2: Int,
		r3: Int,
		total: Int
	): Pair<Int, Char>? {
		val lScore = bestPatternMatch(r0, r1, r2, r3, total, L_PATTERNS)
		val gScore = bestPatternMatch(r0, r1, r2, r3, total, G_PATTERNS)
		return when {
			lScore == null && gScore == null -> null
			gScore == null -> Pair(lScore!!.first, 'L')
			lScore == null -> Pair(gScore.first, 'G')
			lScore.second <= gScore.second -> Pair(lScore.first, 'L')
			else -> Pair(gScore.first, 'G')
		}
	}

	private fun matchPattern(
		r0: Int,
		r1: Int,
		r2: Int,
		r3: Int,
		total: Int,
		patterns: Array<IntArray>
	): Int? {
		return bestPatternMatch(r0, r1, r2, r3, total, patterns)?.first
	}

	private fun bestPatternMatch(
		r0: Int,
		r1: Int,
		r2: Int,
		r3: Int,
		total: Int,
		patterns: Array<IntArray>
	): Pair<Int, Float>? {
		if (total <= 0) return null
		val n0 = (r0 * 7.0f) / total
		val n1 = (r1 * 7.0f) / total
		val n2 = (r2 * 7.0f) / total
		val n3 = (r3 * 7.0f) / total

		var bestDigit = -1
		var bestVariance = 0.68f
		for (d in patterns.indices) {
			val p = patterns[d]
			val e0 = abs(n0 - p[0])
			val e1 = abs(n1 - p[1])
			val e2 = abs(n2 - p[2])
			val e3 = abs(n3 - p[3])
			if (e0 > 0.62f || e1 > 0.62f || e2 > 0.62f || e3 > 0.62f) continue
			val totalErr = (e0 + e1 + e2 + e3) / 4.0f
			if (totalErr < bestVariance) {
				bestVariance = totalErr
				bestDigit = d
			}
		}
		return if (bestDigit >= 0) Pair(bestDigit, bestVariance) else null
	}

	private fun approxEqual(value: Int, target: Float, toleranceFraction: Float): Boolean {
		return abs(value - target) <= target * toleranceFraction
	}

	private fun verifyChecksum(digits: IntArray): Boolean {
		var sum = 0
		val len = digits.size
		for (i in 0 until len - 1) {
			val weight = if ((len - 2 - i) % 2 == 0) 3 else 1
			sum += digits[i] * weight
		}
		val check = (10 - (sum % 10)) % 10
		return check == digits[len - 1]
	}
}
