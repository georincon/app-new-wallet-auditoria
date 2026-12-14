package eu.europa.ec.uilogic.navigation.helper

/**
 * Recuerda si la oferta de credencial que se esta atendiendo llego desde fuera de la wallet (un enlace
 * `openid-credential-offer://` abierto desde el navegador del mismo dispositivo) y no escaneada dentro de ella.
 * Si el usuario cancela, solo en ese caso tiene sentido devolverlo a la aplicacion de la que vino.
 */
object ExternalOfferOrigin {
    @Volatile
    var active: Boolean = false

    /** Devuelve si venia de fuera y borra la marca. */
    fun consume(): Boolean = active.also { active = false }
}
