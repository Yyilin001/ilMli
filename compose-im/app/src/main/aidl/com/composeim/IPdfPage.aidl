package com.composeim;
import android.os.ParcelFileDescriptor;
import com.composeim.IPdfResult;

oneway interface IPdfPage {
    void render(in ParcelFileDescriptor document, int pageIndex, IPdfResult result);
}
