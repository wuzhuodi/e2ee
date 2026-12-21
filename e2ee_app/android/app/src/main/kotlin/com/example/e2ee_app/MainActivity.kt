package com.example.e2ee_app

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 防截屏与后台任务切换器缩略图隐私保护
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
