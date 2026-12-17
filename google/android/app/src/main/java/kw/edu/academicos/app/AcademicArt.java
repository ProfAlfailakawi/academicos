package kw.edu.academicos.app;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import java.util.List;

/** The widgets' own drawing (apple/ios/App/Shared/AcademicGlanceArt.swift): the reviewer's seal and the path of stations. */
final class AcademicArt {
    private static Paint stroke(Context context, int color, float width) {
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(context.getColor(color));
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(width);
        paint.setStrokeCap(Paint.Cap.ROUND);
        return paint;
    }

    private static Paint fill(Context context, int color) {
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(context.getColor(color));
        return paint;
    }

    /** The days left, stamped. The seven outer ticks close in as the week does. */
    static Bitmap seal(Context context, int days, String unit) {
        float d = context.getResources().getDisplayMetrics().density;
        int side = Math.round(76 * d);
        Bitmap bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        float edge = side * 0.04f, mid = side / 2f;
        RectF ring = new RectF(edge, edge, side - edge, side - edge);
        for (int i = 0; i < 7; i++) {
            canvas.drawArc(ring, -90 + i * 360f / 7 + 8, 360f / 7 - 16, false,
                stroke(context, i < 7 - Math.min(days, 7) ? R.color.gw_seal : R.color.gw_line, side * 0.05f));
        }
        canvas.drawCircle(mid, mid, side * 0.38f, stroke(context, R.color.gw_seal, 1.2f * d));
        Paint dashed = stroke(context, R.color.gw_seal, 0.8f * d);
        dashed.setPathEffect(new DashPathEffect(new float[] {2 * d, 3 * d}, 0));
        canvas.drawCircle(mid, mid, side * 0.33f, dashed);
        canvas.rotate(-5, mid, mid);
        Paint text = fill(context, R.color.gw_ink);
        text.setTextAlign(Paint.Align.CENTER);
        text.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        text.setTextSize(side * 0.32f);
        canvas.drawText(days == 0 ? "!" : String.valueOf(days), mid, mid + side * 0.05f, text);
        text.setTypeface(Typeface.DEFAULT_BOLD);
        text.setTextSize(side * 0.12f);
        canvas.drawText(unit, mid, mid + side * 0.21f, text);
        return bitmap;
    }

    /** Passed: filled. Next: the seal's colour. Ahead: hollow, on a dashed line. The final one is a diamond. */
    static Bitmap track(Context context, List<AcademicGlance.Station> shown, boolean received, long now, boolean rightToLeft, int widthDp) {
        float d = context.getResources().getDisplayMetrics().density;
        // Kept well under the RemoteViews bitmap budget on dense and wide screens.
        float scale = Math.min(d, 2.5f);
        int width = Math.round(Math.max(120, Math.min(widthDp - 32, 360)) * scale), height = Math.round(36 * scale);
        Bitmap bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        int n = shown.size();
        float inset = 9 * scale;
        float[] x = new float[n], y = new float[n];
        for (int i = 0; i < n; i++) {
            float t = n == 1 ? 0.5f : (float) i / (n - 1);
            float at = inset + t * (width - 2 * inset);
            x[i] = rightToLeft ? width - at : at;
            y[i] = height / 2f + (n == 1 ? 0 : (i % 2 == 0 ? 7 : -7) * scale);
        }
        int next = -1;
        for (int i = 0; i < n && !received; i++) {
            if (shown.get(i).at > now) {
                next = i;
                break;
            }
        }
        for (int i = 1; i < n; i++) {
            boolean done = received || shown.get(i).at <= now;
            Paint line = stroke(context, done ? R.color.gw_brand : R.color.gw_line, 2 * scale);
            if (!done) line.setPathEffect(new DashPathEffect(new float[] {4 * scale, 4 * scale}, 0));
            Path path = new Path();
            path.moveTo(x[i - 1], y[i - 1]);
            float mid = (x[i - 1] + x[i]) / 2;
            path.cubicTo(mid, y[i - 1], mid, y[i], x[i], y[i]);
            canvas.drawPath(path, line);
        }
        for (int i = 0; i < n; i++) {
            AcademicGlance.Station s = shown.get(i);
            boolean done = received || s.at <= now;
            float r = (i == next ? 7 : 5) * scale;
            Path mark = new Path();
            if (s.last) {
                mark.moveTo(x[i], y[i] - r - scale);
                mark.lineTo(x[i] + r + scale, y[i]);
                mark.lineTo(x[i], y[i] + r + scale);
                mark.lineTo(x[i] - r - scale, y[i]);
                mark.close();
            } else {
                mark.addCircle(x[i], y[i], r, Path.Direction.CW);
            }
            canvas.drawPath(mark, fill(context, i == next ? R.color.gw_seal : done ? R.color.gw_brand : R.color.gw_paper));
            if (i != next && !done) canvas.drawPath(mark, stroke(context, R.color.gw_brand, 1.5f * scale));
        }
        return bitmap;
    }
}
