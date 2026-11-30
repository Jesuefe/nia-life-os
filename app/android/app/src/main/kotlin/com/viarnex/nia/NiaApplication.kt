package com.viarnex.nia

import android.app.Application

class NiaApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Notifier.createChannels(this)
    }
}
