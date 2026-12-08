using System;
using System.Reflection;
using System.Runtime.InteropServices;

// IID and Connect vtable verified against the installed 8.3 comcntr.dll type library.
// Early binding avoids requiring the optional type-library registration in Windows.
[ComImport, Guid("ba4e52bd-dcb2-4bf7-bb29-84c1ca456a8f"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
internal interface ITradeFlowConnector
{
    [return: MarshalAs(UnmanagedType.IDispatch)]
    object Connect([MarshalAs(UnmanagedType.BStr)] string connectionString);
}

public static class TradeFlowComRunner
{
    private static object Property(object target, string name)
    {
        return target.GetType().InvokeMember(name, BindingFlags.GetProperty, null, target, null);
    }
    private static object Call(object target, string name, object[] arguments)
    {
        return target.GetType().InvokeMember(name, BindingFlags.InvokeMethod, null, target, arguments);
    }
    private static void Release(object value)
    {
        if (value != null && Marshal.IsComObject(value)) Marshal.FinalReleaseComObject(value);
    }
    public static string Run(string connection, string processorPath, string method, string[] arguments)
    {
        object connector=null, session=null, manager=null, processor=null, metadata=null, protection=null;
        try
        {
            Type type=Type.GetTypeFromProgID("V83.COMConnector", true);
            connector=Activator.CreateInstance(type);
            session=((ITradeFlowConnector)connector).Connect(connection);
            if (String.IsNullOrEmpty(processorPath))
            {
                metadata=Property(session,"Metadata");
                return Convert.ToString(Property(metadata,"Name"));
            }
            manager=Property(session,"ExternalDataProcessors");
            // Per-load description for the project's own, locally built test processor.
            // No platform-wide security or Windows registration settings are changed.
            protection=Call(session,"NewObject",new object[] { "ОписаниеЗащитыОтОпасныхДействий" });
            protection.GetType().InvokeMember("ПредупреждатьОбОпасныхДействиях",BindingFlags.SetProperty,null,protection,new object[] { false });
            processor=Call(manager,"Create",new object[] { processorPath, false, protection });
            object[] values=new object[arguments.Length];
            for(int i=0;i<arguments.Length;i++) values[i]=arguments[i];
            return Convert.ToString(Call(processor,method,values));
        }
        finally
        {
            Release(metadata); Release(processor); Release(protection); Release(manager); Release(session); Release(connector);
            GC.Collect(); GC.WaitForPendingFinalizers();
        }
    }
}
