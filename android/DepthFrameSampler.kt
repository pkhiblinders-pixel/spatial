package com.bhaaje.akscan

import com.google.ar.core.Frame
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.NotYetAvailableException
import java.nio.ByteOrder

// Integration module: call on each ARCore frame after enabling AUTOMATIC depth mode.
// Depth samples retain camera-frame coordinates; do not merge without pose registration.
object DepthFrameSampler {
    data class Point(val u: Int, val v: Int, val depthMillimetres: Int)
    data class Sample(val timestampNanos: Long, val cameraPose: FloatArray, val width: Int, val height: Int, val points: List<Point>)
    fun sample(frame: Frame, stride: Int = 8): Sample? {
        require(stride > 0)
        if (frame.camera.trackingState != TrackingState.TRACKING) return null
        return try {
            frame.acquireDepthImage16Bits().use { image ->
                val plane = image.planes[0]
                val buffer = plane.buffer.order(ByteOrder.LITTLE_ENDIAN)
                val points = ArrayList<Point>()
                for (y in 0 until image.height step stride) for (x in 0 until image.width step stride) {
                    val offset = y * plane.rowStride + x * plane.pixelStride
                    if (offset + 1 >= buffer.limit()) continue
                    val mm = buffer.getShort(offset).toInt() and 0xffff
                    if (mm > 0) points.add(Point(x, y, mm))
                }
                val pose = FloatArray(16)
                frame.camera.pose.toMatrix(pose, 0)
                Sample(image.timestamp, pose, image.width, image.height, points)
            }
        } catch (_: NotYetAvailableException) { null }
    }
}
