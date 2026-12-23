package im.rtc;

import com.android.build.api.instrumentation.AsmClassVisitorFactory;
import com.android.build.api.instrumentation.ClassContext;
import com.android.build.api.instrumentation.ClassData;
import com.android.build.api.instrumentation.InstrumentationParameters;
import org.objectweb.asm.ClassVisitor;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

/** LiveKit Android 2.32.0 only. Remove when transport negotiation stops cancelling in-flight offers. */
public abstract class LiveKitNegotiation implements AsmClassVisitorFactory<InstrumentationParameters.None> {
    private static final String SIGNATURE =
            "(JLkotlinx/coroutines/CoroutineScope;Lkotlin/jvm/functions/Function2;)Lkotlin/jvm/functions/Function1;";

    @Override public boolean isInstrumentable(ClassData data) {
        return data.getClassName().equals("io.livekit.android.room.PeerConnectionTransport");
    }

    @Override public ClassVisitor createClassVisitor(ClassContext context, ClassVisitor next) {
        return new ClassVisitor(Opcodes.ASM9, next) {
            private int replacements;

            @Override public MethodVisitor visitMethod(int access, String name, String desc, String signature, String[] errors) {
                MethodVisitor method = super.visitMethod(access, name, desc, signature, errors);
                if (!name.equals("<init>")) return method;
                return new MethodVisitor(Opcodes.ASM9, method) {
                    @Override public void visitMethodInsn(int opcode, String owner, String name, String desc, boolean itf) {
                        if (opcode == Opcodes.INVOKESTATIC && owner.equals("io/livekit/android/util/CoroutineUtilKt")
                                && name.equals("debounce") && desc.equals(SIGNATURE)) {
                            replacements++;
                            owner = "com/composeim/OfferQueueKt";
                            name = "queueOffers";
                        }
                        super.visitMethodInsn(opcode, owner, name, desc, itf);
                    }
                };
            }

            @Override public void visitEnd() {
                if (replacements != 1) throw new IllegalStateException("Review the LiveKit negotiation workaround");
                super.visitEnd();
            }
        };
    }
}
