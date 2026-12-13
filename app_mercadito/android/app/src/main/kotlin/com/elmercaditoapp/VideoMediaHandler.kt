package com.elmercaditoapp

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.Matrix
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.graphics.SurfaceTexture
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Canal nativo de inspección y compresión H.264/MP4 para videos de productos.
 * Garantiza un límite estricto de 15 segundos, techo de bitrate (Mbps) y tamaño máximo.
 */
class VideoMediaHandler(private val mainHandler: Handler = Handler(Looper.getMainLooper())) {
    private val executor = Executors.newSingleThreadExecutor()

    fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "inspectAndOptimizeVideo") {
            result.notImplemented()
            return
        }

        val inputPath = call.argument<String>("inputPath")
        val outputPath = call.argument<String>("outputPath")
        val maxDurationMs = (call.argument<Number>("maxDurationMs") ?: 15300).toLong()
        val targetBitrateBps = (call.argument<Number>("targetBitrateBps") ?: 1800000).toInt()
        val maxBitrateBps = (call.argument<Number>("maxBitrateBps") ?: 2500000).toInt()
        val maxDimension = (call.argument<Number>("maxDimension") ?: 1280).toInt()
        val maxSizeBytes = (call.argument<Number>("maxSizeBytes") ?: 5242880L).toLong()

        if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
            result.error("INVALID_MEDIA", "Rutas de entrada y salida de video requeridas.", null)
            return
        }

        executor.execute {
            try {
                val response = processVideo(
                    inputPath = inputPath,
                    outputPath = outputPath,
                    maxDurationMs = maxDurationMs,
                    targetBitrateBps = targetBitrateBps,
                    maxBitrateBps = maxBitrateBps,
                    maxDimension = maxDimension,
                    maxSizeBytes = maxSizeBytes,
                )
                mainHandler.post { result.success(response) }
            } catch (e: VideoValidationFailure) {
                File(outputPath).delete()
                mainHandler.post { result.error(e.code, e.message, null) }
            } catch (e: Exception) {
                File(outputPath).delete()
                mainHandler.post {
                    result.error(
                        "OPTIMIZATION_FAILED",
                        e.message ?: "No se pudo analizar ni optimizar el video.",
                        null,
                    )
                }
            }
        }
    }

    fun shutdown() {
        executor.shutdownNow()
    }

    private class VideoValidationFailure(val code: String, override val message: String) : Exception(message)

    private fun processVideo(
        inputPath: String,
        outputPath: String,
        maxDurationMs: Long,
        targetBitrateBps: Int,
        maxBitrateBps: Int,
        maxDimension: Int,
        maxSizeBytes: Long,
    ): Map<String, Any> {
        val inputFile = File(inputPath)
        if (!inputFile.exists() || inputFile.length() <= 0L) {
            throw VideoValidationFailure("INVALID_MEDIA", "No se encontró el archivo de video seleccionado.")
        }

        val initialSize = inputFile.length()
        val retriever = MediaMetadataRetriever()
        var durationMs = 0L
        var width = 0
        var height = 0
        var rotation = 0
        var rawBitrateBps = 0

        try {
            retriever.setDataSource(inputPath)
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            rawBitrateBps = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toIntOrNull() ?: 0
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        if (durationMs <= 0L) {
            throw VideoValidationFailure("INVALID_MEDIA", "No fue posible determinar la duración del video.")
        }

        if (durationMs > maxDurationMs) {
            val secStr = String.format("%.1f", durationMs / 1000.0)
            throw VideoValidationFailure(
                "VIDEO_TOO_LONG",
                "El video dura ${secStr}s y supera el máximo permitido de 15 segundos.",
            )
        }

        val effectiveW = if (rotation == 90 || rotation == 270) height else width
        val effectiveH = if (rotation == 90 || rotation == 270) width else height
        val estimatedBitrate = if (rawBitrateBps > 0) {
            rawBitrateBps
        } else {
            ((initialSize * 8.0) / (durationMs / 1000.0)).roundToInt()
        }

        val needsCompression =
            estimatedBitrate > targetBitrateBps ||
                max(effectiveW, effectiveH) > maxDimension ||
                initialSize > maxSizeBytes

        if (!needsCompression) {
            inputFile.copyTo(File(outputPath), overwrite = true)
            return mapOf(
                "outputPath" to outputPath,
                "durationMs" to durationMs,
                "width" to (if (effectiveW > 0) effectiveW else 1280),
                "height" to (if (effectiveH > 0) effectiveH else 720),
                "bitrateBps" to estimatedBitrate,
                "originalBitrateBps" to estimatedBitrate,
                "sizeBytes" to initialSize,
                "wasTranscoded" to false,
            )
        }

        // Calcular dimensiones pares escaladas a máx 720p (1280px lado mayor)
        val baseW = if (effectiveW > 0) effectiveW else 1280
        val baseH = if (effectiveH > 0) effectiveH else 720
        val longest = max(baseW, baseH)
        val scale = if (longest > maxDimension) maxDimension.toDouble() / longest.toDouble() else 1.0
        val outW = (((baseW * scale).roundToInt() / 2) * 2).coerceAtLeast(320)
        val outH = (((baseH * scale).roundToInt() / 2) * 2).coerceAtLeast(240)

        var transcoded = false
        try {
            transcodeVideoH264(
                inputPath = inputPath,
                outputPath = outputPath,
                targetWidth = outW,
                targetHeight = outH,
                targetBitrateBps = targetBitrateBps,
            )
            transcoded = File(outputPath).exists() && File(outputPath).length() > 0L
        } catch (_: Exception) {
            File(outputPath).delete()
            transcoded = false
        }

        if (transcoded) {
            val outFile = File(outputPath)
            val outSize = outFile.length()
            if (outSize > 0L && outSize < initialSize && outSize <= maxSizeBytes) {
                val outBitrate = ((outSize * 8.0) / (durationMs / 1000.0)).roundToInt()
                if (outBitrate <= maxBitrateBps + 50000) {
                    return mapOf(
                        "outputPath" to outputPath,
                        "durationMs" to durationMs,
                        "width" to outW,
                        "height" to outH,
                        "bitrateBps" to outBitrate,
                        "originalBitrateBps" to estimatedBitrate,
                        "sizeBytes" to outSize,
                        "wasTranscoded" to true,
                    )
                }
            }
            outFile.delete()
        }

        // Si el hardware no transcodificó o el archivo ya cumplía el techo estricto
        if (estimatedBitrate <= maxBitrateBps && initialSize <= maxSizeBytes) {
            inputFile.copyTo(File(outputPath), overwrite = true)
            return mapOf(
                "outputPath" to outputPath,
                "durationMs" to durationMs,
                "width" to baseW,
                "height" to baseH,
                "bitrateBps" to estimatedBitrate,
                "originalBitrateBps" to estimatedBitrate,
                "sizeBytes" to initialSize,
                "wasTranscoded" to false,
            )
        }

        if (estimatedBitrate > maxBitrateBps) {
            val mbpsStr = String.format("%.2f", estimatedBitrate / 1000000.0)
            throw VideoValidationFailure(
                "VIDEO_BITRATE_TOO_HIGH",
                "La tasa de bits del video ($mbpsStr Mbps) supera el límite de ${maxBitrateBps / 1000000.0} Mbps.",
            )
        }

        throw VideoValidationFailure(
            "VIDEO_TOO_LARGE",
            "El archivo de video supera el tamaño máximo permitido de 5 MB tras intentar optimizarlo.",
        )
    }

    private fun transcodeVideoH264(
        inputPath: String,
        outputPath: String,
        targetWidth: Int,
        targetHeight: Int,
        targetBitrateBps: Int,
    ) {
        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var eglSurfaceHelper: EglInputSurface? = null
        var outputSurfaceHelper: CodecOutputSurface? = null

        try {
            videoExtractor.setDataSource(inputPath)
            val videoTrackIdx = findTrackIndex(videoExtractor, "video/")
            if (videoTrackIdx < 0) {
                throw VideoValidationFailure("INVALID_MEDIA", "El archivo no contiene pista de video válida.")
            }

            videoExtractor.selectTrack(videoTrackIdx)
            val inputVideoFormat = videoExtractor.getTrackFormat(videoTrackIdx)
            val inputMime = inputVideoFormat.getString(MediaFormat.KEY_MIME)
                ?: throw VideoValidationFailure("INVALID_MEDIA", "Códec de video no reconocido.")

            val encFormat = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, targetWidth, targetHeight).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, targetBitrateBps)
                setInteger(MediaFormat.KEY_FRAME_RATE, 30)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            }

            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            encoder.configure(encFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val encoderInputSurface = encoder.createInputSurface()
            eglSurfaceHelper = EglInputSurface(encoderInputSurface)
            eglSurfaceHelper.makeCurrent()
            encoder.start()

            outputSurfaceHelper = CodecOutputSurface(targetWidth, targetHeight)
            decoder = MediaCodec.createDecoderByType(inputMime)
            decoder.configure(inputVideoFormat, outputSurfaceHelper.surface, null, 0)
            decoder.start()

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            // Configurar pista de audio pass-through (AAC) si existe
            audioExtractor.setDataSource(inputPath)
            val audioTrackIdx = findTrackIndex(audioExtractor, "audio/")
            var audioFormat: MediaFormat? = null
            if (audioTrackIdx >= 0) {
                val candidateAudio = audioExtractor.getTrackFormat(audioTrackIdx)
                val audioMime = candidateAudio.getString(MediaFormat.KEY_MIME) ?: ""
                if (audioMime.contains("mp4a", ignoreCase = true) || audioMime.contains("aac", ignoreCase = true)) {
                    audioExtractor.selectTrack(audioTrackIdx)
                    audioFormat = candidateAudio
                }
            }

            var muxerVideoTrack = -1
            var muxerAudioTrack = -1
            var muxerStarted = false

            val pendingAudioSamples = mutableListOf<Pair<ByteArray, MediaCodec.BufferInfo>>()
            if (audioFormat != null) {
                val audioBuf = ByteBuffer.allocate(256 * 1024)
                while (true) {
                    val sampleSize = audioExtractor.readSampleData(audioBuf, 0)
                    if (sampleSize < 0) break
                    val info = MediaCodec.BufferInfo().apply {
                        set(0, sampleSize, audioExtractor.sampleTime, audioExtractor.sampleFlags)
                    }
                    val copy = ByteArray(sampleSize)
                    audioBuf.position(0)
                    audioBuf.get(copy, 0, sampleSize)
                    pendingAudioSamples.add(copy to info)
                    audioExtractor.advance()
                }
            }

            val decInfo = MediaCodec.BufferInfo()
            val encInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            var encoderDone = false
            val timeoutUs = 10000L

            while (!encoderDone) {
                if (!inputDone) {
                    val inIdx = decoder.dequeueInputBuffer(timeoutUs)
                    if (inIdx >= 0) {
                        val inBuf = decoder.getInputBuffer(inIdx)!!
                        val sampleSize = videoExtractor.readSampleData(inBuf, 0)
                        if (sampleSize < 0) {
                            decoder.queueInputBuffer(inIdx, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(inIdx, 0, sampleSize, videoExtractor.sampleTime, 0)
                            videoExtractor.advance()
                        }
                    }
                }

                var decoderOutputAvailable = !outputDone
                var encoderOutputAvailable = true

                while (decoderOutputAvailable || encoderOutputAvailable) {
                    val encStatus = encoder.dequeueOutputBuffer(encInfo, timeoutUs)
                    when {
                        encStatus == MediaCodec.INFO_TRY_AGAIN_LATER -> encoderOutputAvailable = false
                        encStatus == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            muxerVideoTrack = muxer.addTrack(encoder.outputFormat)
                            if (audioFormat != null) {
                                muxerAudioTrack = muxer.addTrack(audioFormat)
                            }
                            muxer.start()
                            muxerStarted = true
                        }
                        encStatus >= 0 -> {
                            val encBuf = encoder.getOutputBuffer(encStatus)!!
                            if ((encInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                                encInfo.size = 0
                            }
                            if (encInfo.size != 0 && muxerStarted) {
                                encBuf.position(encInfo.offset)
                                encBuf.limit(encInfo.offset + encInfo.size)
                                muxer.writeSampleData(muxerVideoTrack, encBuf, encInfo)
                            }
                            encoder.releaseOutputBuffer(encStatus, false)
                            if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                encoderDone = true
                                break
                            }
                        }
                    }

                    if (encStatus != MediaCodec.INFO_TRY_AGAIN_LATER) continue

                    if (!outputDone) {
                        val decStatus = decoder.dequeueOutputBuffer(decInfo, timeoutUs)
                        when {
                            decStatus == MediaCodec.INFO_TRY_AGAIN_LATER -> decoderOutputAvailable = false
                            decStatus >= 0 -> {
                                val doRender = decInfo.size != 0
                                decoder.releaseOutputBuffer(decStatus, doRender)
                                if (doRender) {
                                    outputSurfaceHelper.awaitNewImage()
                                    outputSurfaceHelper.drawImage()
                                    eglSurfaceHelper.setPresentationTime(decInfo.presentationTimeUs * 1000L)
                                    eglSurfaceHelper.swapBuffers()
                                }
                                if ((decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                    outputDone = true
                                    encoder.signalEndOfInputStream()
                                }
                            }
                        }
                    } else {
                        decoderOutputAvailable = false
                    }
                }
            }

            if (muxerStarted && muxerAudioTrack >= 0) {
                for ((bytes, info) in pendingAudioSamples) {
                    muxer.writeSampleData(muxerAudioTrack, ByteBuffer.wrap(bytes), info)
                }
            }
        } finally {
            try { outputSurfaceHelper?.release() } catch (_: Exception) {}
            try { eglSurfaceHelper?.release() } catch (_: Exception) {}
            try { decoder?.stop(); decoder?.release() } catch (_: Exception) {}
            try { encoder?.stop(); encoder?.release() } catch (_: Exception) {}
            try { muxer?.stop(); muxer?.release() } catch (_: Exception) {}
            try { videoExtractor.release() } catch (_: Exception) {}
            try { audioExtractor.release() } catch (_: Exception) {}
        }
    }

    private fun findTrackIndex(extractor: MediaExtractor, mimePrefix: String): Int {
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME)
            if (mime != null && mime.startsWith(mimePrefix)) {
                return i
            }
        }
        return -1
    }

    private class EglInputSurface(private val surface: Surface) {
        private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
        private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
        private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE

        init {
            eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            EGL14.eglInitialize(eglDisplay, version, 0, version, 1)
            val attribList = intArrayOf(
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                0x3142, 1, // EGL_RECORDABLE_ANDROID
                EGL14.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            EGL14.eglChooseConfig(eglDisplay, attribList, 0, configs, 0, configs.size, numConfigs, 0)
            val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
            eglContext = EGL14.eglCreateContext(eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
            val surfaceAttribs = intArrayOf(EGL14.EGL_NONE)
            eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, configs[0], surface, surfaceAttribs, 0)
        }

        fun makeCurrent() {
            EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
        }

        fun swapBuffers() {
            EGL14.eglSwapBuffers(eglDisplay, eglSurface)
        }

        fun setPresentationTime(nsecs: Long) {
            EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, nsecs)
        }

        fun release() {
            if (eglDisplay !== EGL14.EGL_NO_DISPLAY) {
                EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                EGL14.eglDestroySurface(eglDisplay, eglSurface)
                EGL14.eglDestroyContext(eglDisplay, eglContext)
                EGL14.eglReleaseThread()
                EGL14.eglTerminate(eglDisplay)
            }
            eglDisplay = EGL14.EGL_NO_DISPLAY
            eglContext = EGL14.EGL_NO_CONTEXT
            eglSurface = EGL14.EGL_NO_SURFACE
            surface.release()
        }
    }

    private class CodecOutputSurface(width: Int, height: Int) : SurfaceTexture.OnFrameAvailableListener {
        private val textureRender = TextureRenderer()
        private var surfaceTexture: SurfaceTexture
        val surface: Surface
        private val frameSyncObject = Object()
        private var frameAvailable = false

        init {
            textureRender.surfaceCreated()
            surfaceTexture = SurfaceTexture(textureRender.textureId)
            surfaceTexture.setOnFrameAvailableListener(this)
            surface = Surface(surfaceTexture)
            GLES20.glViewport(0, 0, width, height)
        }

        override fun onFrameAvailable(st: SurfaceTexture?) {
            synchronized(frameSyncObject) {
                frameAvailable = true
                frameSyncObject.notifyAll()
            }
        }

        fun awaitNewImage() {
            val timeoutMs = 2500L
            synchronized(frameSyncObject) {
                while (!frameAvailable) {
                    frameSyncObject.wait(timeoutMs)
                    if (!frameAvailable) {
                        throw RuntimeException("Tiempo de espera agotado al decodificar cuadro de video.")
                    }
                }
                frameAvailable = false
            }
            surfaceTexture.updateTexImage()
        }

        fun drawImage() {
            textureRender.drawFrame(surfaceTexture)
        }

        fun release() {
            surface.release()
            surfaceTexture.release()
        }
    }

    private class TextureRenderer {
        private val triangleVerticesData = floatArrayOf(
            -1.0f, -1.0f, 0.0f, 0.0f, 0.0f,
             1.0f, -1.0f, 0.0f, 1.0f, 0.0f,
            -1.0f,  1.0f, 0.0f, 0.0f, 1.0f,
             1.0f,  1.0f, 0.0f, 1.0f, 1.0f
        )
        private val triangleVertices: FloatBuffer = ByteBuffer
            .allocateDirect(triangleVerticesData.size * 4)
            .order(ByteOrder.nativeOrder())
            .asFloatBuffer()
            .apply { put(triangleVerticesData); position(0) }

        private val mvpMatrix = FloatArray(16)
        private val stMatrix = FloatArray(16)
        private var program = 0
        var textureId = -12345
        private var uMvpMatrixHandle = 0
        private var uStMatrixHandle = 0
        private var aPositionHandle = 0
        private var aTextureHandle = 0

        fun surfaceCreated() {
            val vertexShader = """
                uniform mat4 uMVPMatrix;
                uniform mat4 uSTMatrix;
                attribute vec4 aPosition;
                attribute vec4 aTextureCoord;
                varying vec2 vTextureCoord;
                void main() {
                    gl_Position = uMVPMatrix * aPosition;
                    vTextureCoord = (uSTMatrix * aTextureCoord).xy;
                }
            """.trimIndent()
            val fragmentShader = """
                #extension GL_OES_EGL_image_external : require
                precision mediump float;
                varying vec2 vTextureCoord;
                uniform samplerExternalOES sTexture;
                void main() {
                    gl_FragColor = texture2D(sTexture, vTextureCoord);
                }
            """.trimIndent()

            val vs = compileShader(GLES20.GL_VERTEX_SHADER, vertexShader)
            val fs = compileShader(GLES20.GL_FRAGMENT_SHADER, fragmentShader)
            program = GLES20.glCreateProgram()
            GLES20.glAttachShader(program, vs)
            GLES20.glAttachShader(program, fs)
            GLES20.glLinkProgram(program)

            aPositionHandle = GLES20.glGetAttribLocation(program, "aPosition")
            aTextureHandle = GLES20.glGetAttribLocation(program, "aTextureCoord")
            uMvpMatrixHandle = GLES20.glGetUniformLocation(program, "uMVPMatrix")
            uStMatrixHandle = GLES20.glGetUniformLocation(program, "uSTMatrix")

            val textures = IntArray(1)
            GLES20.glGenTextures(1, textures, 0)
            textureId = textures[0]
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
            GLES20.glTexParameterf(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR.toFloat())
            GLES20.glTexParameterf(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR.toFloat())
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        }

        fun drawFrame(st: SurfaceTexture) {
            st.getTransformMatrix(stMatrix)
            Matrix.setIdentityM(mvpMatrix, 0)
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
            GLES20.glUseProgram(program)
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)

            triangleVertices.position(0)
            GLES20.glVertexAttribPointer(aPositionHandle, 3, GLES20.GL_FLOAT, false, 20, triangleVertices)
            GLES20.glEnableVertexAttribArray(aPositionHandle)

            triangleVertices.position(3)
            GLES20.glVertexAttribPointer(aTextureHandle, 2, GLES20.GL_FLOAT, false, 20, triangleVertices)
            GLES20.glEnableVertexAttribArray(aTextureHandle)

            GLES20.glUniformMatrix4fv(uMvpMatrixHandle, 1, false, mvpMatrix, 0)
            GLES20.glUniformMatrix4fv(uStMatrixHandle, 1, false, stMatrix, 0)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            GLES20.glFinish()
        }

        private fun compileShader(type: Int, src: String): Int {
            val shader = GLES20.glCreateShader(type)
            GLES20.glShaderSource(shader, src)
            GLES20.glCompileShader(shader)
            return shader
        }
    }
}
