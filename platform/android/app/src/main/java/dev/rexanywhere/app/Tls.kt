package dev.rexanywhere.app

import dev.swiftmultiplatform.platform.AndroidCapabilityDispatcher
import dev.swiftmultiplatform.platform.AndroidCapabilityPlugin
import dev.swiftmultiplatform.platform.CapabilityRequest
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.security.cert.CertificateException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.SNIHostName
import javax.net.ssl.SSLPeerUnverifiedException
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory

/** One secure connection: the system's trust store, the host's name checked, SNI set. */
private class Tls(val plain: Socket, val socket: SSLSocket) {
    val writer = Executors.newSingleThreadExecutor()
    private val buffer = ByteArray(65536)

    fun send(bytes: ByteArray) = writer.execute {
        // What fails here shows as a lost connection at the reader.
        runCatching { socket.outputStream.write(bytes); socket.outputStream.flush() }.onFailure { close() }
    }

    /** Empty at the end, null when the time passed with nothing. A negative time waits forever. */
    fun receive(timeout: Int): ByteArray? = try {
        socket.soTimeout = maxOf(timeout, 0)
        val count = socket.inputStream.read(buffer)
        if (count < 0) ByteArray(0) else buffer.copyOf(count)
    } catch (e: SocketTimeoutException) {
        null
    }

    /** The plain socket goes first: it wakes a reader or writer that waits. */
    fun close() {
        runCatching { plain.close() }
        runCatching { socket.close() }
    }

    companion object {
        fun open(host: String, port: Int, timeout: Int): Tls {
            val plain = Socket()
            try {
                plain.connect(InetSocketAddress(host, port), timeout)
                plain.tcpNoDelay = true
                plain.soTimeout = timeout
                val socket = (SSLSocketFactory.getDefault() as SSLSocketFactory).createSocket(plain, host, port, true) as SSLSocket
                val parameters = socket.sslParameters
                parameters.endpointIdentificationAlgorithm = "HTTPS"
                // A name, not an address: an address has no SNI.
                if (!host.contains(':') && host.any { it.isLetter() }) parameters.serverNames = listOf(SNIHostName(host.trimEnd('.')))
                socket.sslParameters = parameters
                socket.startHandshake()
                return Tls(plain, socket)
            } catch (e: Exception) {
                runCatching { plain.close() }
                throw e
            }
        }
    }
}

/** Secure connections for Swift's `JavaTlsTransport`. Nothing here waits on the main thread. */
class TlsPlugin : AndroidCapabilityPlugin {
    private val threads = Executors.newCachedThreadPool()
    private val open = ConcurrentHashMap<Long, Tls>()
    private val last = AtomicLong()

    override fun registerCapabilities(dispatcher: AndroidCapabilityDispatcher) {
        dispatcher.capability("rexanywhere.tls.open") { request ->
            val host: String = request.field("host")
            val port = request.field<Long>("port").toInt()
            val timeout = request.field<Long>("timeout").toInt()
            answer(request) {
                val id = last.incrementAndGet()
                open[id] = Tls.open(host, port, timeout)
                id
            }
        }
        dispatcher.capability("rexanywhere.tls.send") { request ->
            open[request.field<Long>("id")]?.send(request.field("bytes"))
            request.success()
        }
        dispatcher.capability("rexanywhere.tls.receive") { request ->
            val tls = open[request.field<Long>("id")]
            val timeout = request.field<Long>("timeout").toInt()
            if (tls == null) request.failure("failed", "the connection is closed") else answer(request) { tls.receive(timeout) }
        }
        dispatcher.capability("rexanywhere.tls.hangUp") { request ->
            val tls = open[request.input as Long]
            // What was sent before goes out first, if it does so soon.
            if (tls != null) threads.execute {
                runCatching { tls.writer.submit {}.get(1, TimeUnit.SECONDS) }
                tls.close()
            }
            request.success()
        }
        dispatcher.capability("rexanywhere.tls.release") { request ->
            open.remove(request.input as Long)?.let { tls ->
                threads.execute {
                    runCatching { tls.writer.submit {}.get(1, TimeUnit.SECONDS) }
                    tls.close()
                    tls.writer.shutdown()
                }
            }
            request.success()
        }
    }

    /** Runs `work` off the main thread and answers with what it gives, or with why it failed. */
    private fun answer(request: CapabilityRequest, work: () -> Any?) = threads.execute {
        try {
            request.success(work())
        } catch (e: Exception) {
            val causes = generateSequence<Throwable>(e) { it.cause }.toList()
            val certificate = causes.firstOrNull { it is CertificateException || it is SSLPeerUnverifiedException }
            // Without the names of the classes that the system puts before what it says.
            val why = if (e is java.net.UnknownHostException) "no such host" else if (e.message?.contains("ECONNREFUSED") == true) "connection refused" else (certificate ?: e).let { it.message ?: it.javaClass.simpleName }.replace(Regex("^([\\w.]+(Exception|Error): )+"), "")
            request.failure(if (certificate == null) "failed" else "certificate", why.trimEnd('.'))
        }
    }
}
