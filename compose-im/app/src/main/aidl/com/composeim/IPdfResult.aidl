package com.composeim;
import android.graphics.Bitmap;

oneway interface IPdfResult {
    void ready(int count, in Bitmap page);
    void failed();
}
