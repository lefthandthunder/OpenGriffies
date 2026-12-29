package website.ctrlaltorion.opengriffies

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/** Photos from the gallery can be huge or HEIC. Both networks take JPEG. */
object ImagePrep {
    private fun readUri(context: Context, uri: Uri): ByteArray {
        return try {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            null
        } ?: throw ApiError(400, "That photo couldn't be read.")
    }

    private fun decodeBytes(data: ByteArray): Bitmap {
        if (data.isEmpty()) throw ApiError(400, "That photo couldn't be read.")
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw ApiError(400, "That photo couldn't be read.")
        var sample = 1
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        while (longest / (sample * 2) >= 4096) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        var bitmap = BitmapFactory.decodeByteArray(data, 0, data.size, options)
            ?: throw ApiError(400, "That photo couldn't be read.")
        // Camera photos carry an orientation tag. Turn them upright before sending.
        val degrees = try {
            when (ExifInterface(ByteArrayInputStream(data)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (e: Exception) {
            0f
        }
        if (degrees != 0f) {
            val matrix = Matrix().apply { postRotate(degrees) }
            val turned = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (turned !== bitmap) bitmap = turned
        }
        return bitmap
    }

    /** A JPEG no larger than `maxSide` on its long edge. */
    fun jpeg(data: ByteArray, maxSide: Int = 2048, quality: Int = 85): ByteArray {
        val source = decodeBytes(data)
        val longest = maxOf(source.width, source.height)
        val scaled = if (longest > maxSide) {
            val scale = maxSide.toFloat() / longest
            Bitmap.createScaledBitmap(source, Math.round(source.width * scale), Math.round(source.height * scale), true)
        } else {
            source
        }
        val out = ByteArrayOutputStream()
        if (!scaled.compress(Bitmap.CompressFormat.JPEG, quality, out)) {
            throw ApiError(400, "That photo couldn't be prepared.")
        }
        return out.toByteArray()
    }

    /** Centre-cropped square thumbnail (Sniffies wants 120×120 beside each profile photo). */
    fun thumbnail(data: ByteArray, side: Int = 120): ByteArray {
        val source = decodeBytes(data)
        val crop = minOf(source.width, source.height)
        val scale = side.toFloat() / crop
        val matrix = Matrix().apply { postScale(scale, scale) }
        val scaled = Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
        val x = maxOf(0, (scaled.width - side) / 2)
        val y = maxOf(0, (scaled.height - side) / 2)
        val square = Bitmap.createBitmap(scaled, x, y, minOf(side, scaled.width), minOf(side, scaled.height))
        val out = ByteArrayOutputStream()
        if (!square.compress(Bitmap.CompressFormat.JPEG, 75, out)) {
            throw ApiError(400, "That photo couldn't be prepared.")
        }
        return out.toByteArray()
    }

    fun jpeg(context: Context, uri: Uri, maxSide: Int = 2048, quality: Int = 85): ByteArray =
        jpeg(readUri(context, uri), maxSide, quality)

    fun thumbnail(context: Context, uri: Uri, side: Int = 120): ByteArray =
        thumbnail(readUri(context, uri), side)
}
